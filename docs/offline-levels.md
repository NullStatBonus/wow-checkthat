# CheckThat — Offline levels, shared server, and secret values

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Offline levels control how closely CheckThat's fake WoW Classic client matches Classic Era and WoW Forever. `ct test` runs **level 11** by default (Blizzard's own UI Lua on every load, delayed shared-server replies, and Forever dungeon secret identities). Use `level = 9` (or `CT_TEST_LEVEL=9`) to test without Blizzard's UI code.

[Offline levels 1–11](#offline-levels-111) · [Level 11](#level-11) · [Shared server](#shared-server) · [Secret values](#secret-values) · [Unmockable functions and script limits](#unmockable-functions-and-script-limits) · [Offline test changelog](offline-changelog.md)

## Offline levels 1–11

Older tests and plans keep their declared `level` so stricter checks never break existing suites. Raise new `offline:` blocks and tests to **level 11** (or **level 9** when Blizzard's UI code is not set up).

| Level | Default for | Blizzard UI code | What it adds |
| --- | --- | --- | --- |
| **1** | `ct offline` when `level` is omitted | No | Baseline fake client (`GetBuildInfo` returns `11507`, `issecurevariable` returns `false` for every name). `ct offline` prints a warning. |
| **2** | Opt-in | No | Reads `## Interface:` from the TOC for `GetBuildInfo`; `issecurevariable` returns `true` for fake-client globals and `false` for addon globals. |
| **3** | Opt-in | No | Real TOC load order, `savedVariables`, `reload` steps, and `groups`. |
| **4** | Opt-in | No | Client event lists with payload validation, plus virtual clock and `wait` steps (`C_Timer`). |
| **5** | Opt-in | No | Client API and widget surfaces, `tocs` (`--client`), `recordings`, `tooltip` steps and hook paths, Lua `hooks`, script-time budget, and broad API mocking. |
| **6** | Opt-in | No | Persistent taint tracking for replaced or mocked game globals. |
| **7** | Opt-in | No | Frames, events, combat, addon metadata, and clocks that answer as the game's do, Blizzard's Lua helpers, measured game data, dialogs (`StaticPopup_Show`), chat output, slash commands, message filters, attributes and state drivers, tooltip text regions, async item data (`uncachedItems`), and character switching (`character`, `perCharacter`). `debug` is hidden in addon code. |
| **8** | Opt-in | No | Dependencies from sibling folders (`Dependencies`, `RequiredDeps`, `OptionalDeps`), TOC conditions and variables, XML frames and Blizzard templates, typed widget methods and one metatable per widget type, and default answers for an idle character, CVars, Settings, `C_AddOns`, addon messages (`ctx.addonSent()`), `C_EncodingUtil`, and Blizzard helpers. |
| **9** | Opt-in (`level = 9` / `CT_TEST_LEVEL=9`) | Optional (`--ui-source`) | Typed defaults for documented unmodeled functions (marked `(typed default)`), full `ctx.character` and `ctx.state` models ([fixtures guide](fixtures.md)), 16-slot backpack with no skill lines, next-frame nested timers, virtual `<Font>` objects, census child keys as frames, ~1,300 more Blizzard templates (warnings for unknown templates), `WorldMapFrame` data providers and pins, `C_CurveUtil`, `ScrollBox` tree views, `MenuUtil`, `AnchorUtil`, `BackdropTemplateMixin`, `SpellMixin`, `GameTooltip:IsOwned`, case-insensitive `GetAddOnMetadata`, `savedVariablesFile`, `ctx.quit`/`ctx.crash`/`ctx.savedText`, visual capture, and opt-in `server` / `secrets`. |
| **10** | Opt-in | Required (`ct setup --ui-source`) | Level 9 with Blizzard's own UI code on every load (login screen, stock windows, and hooks hearing Blizzard calls). `CreateFrame` raises on unknown templates (except load-on-demand Blizzard templates), unset keys on Blizzard frames read `nil`, `failOnError` defaults to `true`, and Blizzard code may change protected frames in combat unless addon code or a tainted global is on the call path. |
| **11** | **`ct test` default** (current) | Required (`ct setup --ui-source`) | Level 10 with `server = true` (delayed server replies), Forever dungeon unit identity secrecy (`secrets = true` on Forever), and `windowAnswers` separation for assumed answers read only by Blizzard windows. |

To see what changes when you run level 9 without Blizzard's UI code, read [What level 9 cannot test](level-9-gaps.md). To prepare Blizzard's UI code once per game version, run `ct setup --ui-source` ([Run Blizzard's own UI Lua](offline-and-recordings.md#run-blizzards-own-ui-lua-optional)).

## Level 11

Level 11 is level 10 with three changes. `ct test` uses it for every test that names no level. Declare it in the offline block of a plan (`level: 11`). A test that passes at level 10 also passes here, unless the addon reads an answer before the server gave it, or uses a hidden identity. If another test fails only at level 11, [report it](troubleshooting.md): that is a fault of the simulator.

- **The server replies later.** Each test has `server = true`. A request such as `BuyMerchantItem` changes nothing until its reply comes, 0.1 seconds later. An addon that reads the money or the bags right after the request fails. Let it wait for the event. Set the `server` option for another delay, and use `ctx.server.plan` for a failure or a lost reply.
- **A dungeon hides who a unit is (Forever).** With `instance = { type = "party" }` or `"raid"` in `ctx.character`, `UnitGUID`, `UnitName` and the other identity functions give the addon a secret value for a unit that no player controls and that is not in the group: a nameplate, the target, the mouseover. The operations of [Secret values](#secret-values) fail without the option. `secrets = false` in the options of a test turns this off.
- **The report names what Blizzard's windows assume.** Blizzard's code can ask for a value that nobody recorded. An example is the character window that reads `UnitStat`. Your addon cannot help that, so it does not lower the score. The report names the answer, and `windowAnswers` in the JSON report lists it as `blizzard.<name>`, or `login.<name>` during the login. So a check of what a window shows can rest on an assumed answer. It counts when your addon or your test makes the call or calls the Blizzard function that makes it, and in most cases when the simulator cannot tell who asked. A value that a Blizzard window hands to a hook or a callback of your addon does not count, as at level 10. Set it in a test of such a hook. Then `chosenDefaults` has it, and the client gets PARTIAL at most. Set such a value with the `clientState` option of the test, which works before the login. A value of the simulated character, such as the power bar of `PlayerFrame`, is not in this list: set it with `ctx.character`.
- **Windows that read a value nobody recorded.** On WoW Forever, entering the world makes Blizzard's code ask `C_AdventureJournal.CanBeShown` and `C_PetJournal.GetNumPets`. No recording holds their answers. The report names them, and the score stays. If your test checks a window that uses them, set them with the option `clientState = { adventureJournal = { canBeShown = false }, petJournal = {} }` of the test, or with `ctx.state`. Classic Era does not have these areas. A frame method without a return value, such as `Minimap:UpdateBlips`, does not count.
- **Answers without a recording.** Your addon can ask for a game rule, an area or a cooldown viewer entry that no recording holds and the test does not set. The answer then goes into `chosenDefaults`. Set it with `ctx.state`, such as `gameRules = { [93] = 2 }`. `areas = { [999999] = false }` says that the area does not exist, and a `cooldownViewer` table is the whole list. A recorded rule also answers `GetGameRuleAsFloat(rule, decimalPlaces)`: 0 stays 0, and another value is divided and counts as assumed.

A reply that follows a server rule goes into `chosenDefaults` as `serverRules.<request>`. The report says that the rules come from documents and emulators, not from a reading of the game. So a test that uses the server gets PARTIAL at most. A function without a stored reading is not an assumed answer by itself: the [evidence list](../tools/clients/evidence.tsv) names those.

### Queries of Blizzard's auction window

The auction window searches and loads its lists by itself. Such a query does not lower the score while your addon and your test use no auction data. The report names it under `windowAnswers` and says that only Blizzard's own window asked. It counts as `serverRules.auctionquery` again in a test where one of these happens:

- Your addon or your test calls an auction function other than `CloseAuctionHouse` and `C_AuctionHouse.MakeItemKey`.
- An item tooltip shows a row of the window, because addons read such tooltips in a hook.
- Your addon or your test handles an event of the answer, such as `AUCTION_ITEM_LIST_UPDATE` or `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED`, also through `EventRegistry`. The events that open and close the auction house do not count.
- Your test plans a query with `ctx.server.plan`, reads `ctx.server.log()` or calls `ctx.state()` without a value.

A reload does not reset this. A post, a bid and a purchase always count, also from Blizzard's buttons. At level 10 and lower every query counts.

The runner does not notice a check that reads the text or the rows of Blizzard's window. It also does not notice a hook on a function of that window, such as `AuctionFrameBrowse_Update`, when the hook calls no auction function. Do not use such a check as evidence.

## Shared server

At level 9 and above, the option `server = true` (enabled by default at level 11) sends requests to a server that has its own state. A reply comes later, on the clock of the test. Use it to test an addon that must not trust its first request. It answers the requests in the table below. Other requests work as before.

```lua
ct.test("a sold-out item costs nothing", { server = { delay = 0.4 } }, function(ctx)
    ctx.character({ money = 100, bags = { [0] = { size = 16, slots = {} } },
        merchant = { name = "Test vendor", items = { { id = 42, name = "Test arrow", price = 10, numAvailable = 1 } } } })
    BuyMerchantItem(1)
    ctx.server.act("Other", "buy", { item = 42 }) -- another player is faster
    ctx.settle()
    ctx.eq(GetMoney(), 100, "money after a purchase that failed")
    ctx.eq(ctx.server.log()[1].result, "sold-out", "the server's answer")
end)
```

- **Options.** `delay` is the time from request to reply in seconds, or `{ least, most }`. The default is 0.1. `seed` is a whole number that sets the delays of a range, so each run is equal. `limits = { buy = { count = 1, seconds = 5 } }` makes the server ignore requests above that rate.
- **`ctx.advance(seconds)`** moves the clock and delivers the replies that are due. **`ctx.settle()`** delivers all of them at once.
- **`ctx.server.plan("buy", plan)`** changes the next request. `{ fail = "cannot-store" }` forces that failure. `{ drop = true }` loses the reply after the server did its work. `{ delay = 4 }` makes one reply late, so a later one can overtake it. `{ order = "money-late" }` picks a recorded order of the events. Each call covers one request.
- **`ctx.server.orders("questreward")`** lists the recorded orders of a flow on this client, the default first. Each has `name`, `events`, `build`, `from` and `kind` (`game` or `earlier build`). Run your test once for each name, because the game does not promise one order.
- **`ctx.server.act(name, "buy", { item = id, count = n })`** is a purchase by another player from the vendor you opened last. Add `vendor` for another one. It returns the result. Your client hears nothing of it.
- **`ctx.server.happen("death", { by = "creature" })`** starts what the server alone starts. `by = "player"` costs no durability. Plan its order with `ctx.server.plan("death", { order = "dead-twice-584ms" })`: one death can send `PLAYER_DEAD` twice, so do not count deaths by the event.
- **Casts.** `CastSpellByID` and the action buttons ask the server. An instant cast is `cast`. A cast with a cast time is `caststart`, then `castend` after the cast time. Give the spell `castTime` in ms and `cooldown` in seconds. At level 10 and up, a spell without `castTime` takes the published cast time, so set `castTime = 0` for an instant cast. Give the player `power` and `spellCosts`. `ctx.server.happen("interrupt", { by = guid })` interrupts the cast. The game can send `UNIT_SPELLCAST_INTERRUPTED` three or four times for one interrupt, so do not count them.
- **Kills.** `ctx.server.happen("kill", { name = "Wolf", level = 20, reputation = { [72] = 25 } })` gives the experience and the reputation of a kill. `elite = true` doubles the experience, `xp` sets it, and `upTo` is the highest rank that the kill can reach. The faction must be in the character's `reputation`. The level can be new before `PLAYER_XP_UPDATE` comes. Groups, dungeons and quest counts of a kill are not modeled.
- **What a spell needs.** Give the spell `gcd` in seconds, `needsStanding`, `outOfCombat`, `needsForm` (the index of a form) or `needsStealth`, and the server refuses the cast when the character does not fit. `needs` is the name in a text such as "Missing reagent: %s". The other refusals in the table come only from `ctx.server.plan`.
- **Damage.** A `hit` pushes a cast back: 1.0 s, then less for each hit, on Era, and 0.5 s on Forever. `castend` then logs `delayed` and runs again at the new end. A `hit` and a `swing` leave at least 1 health, so use `death` and `kill` for the end of a fight. Channels stay outside the server.
- **The server decides first.** It knows what it did before the client hears of it. So a stop can come too late for a cast that the server finished, and only one of two ways back to life counts. A press near the end of a cast is refused. The queue of WoW Forever for the last 400 ms is not modeled.
- **A reload** keeps health, power, cooldowns, auras, reputation, rest and death. The 6 minutes to the release go on. Each character has its own waits.
- **Back to life** brings half of the mana. An offer can say `mana`. Rage is gone.
- **`ctx.server.log()`** lists each request with `kind`, `by`, `args`, `result` and `state`: `sent`, `handled` (the server did it), `heard` (the client knows it), `lost` or `ignored`.
- **Failures.** `{ fail = name }` takes a name from the table. A request over the limit gets `over-limit`.

### Supported flows and failures

| Flow | Request | Success | Failures |
|---|---|---|---|
| `buy` | `BuyMerchantItem` | `bought` | `sold-out`, `reputation-too-low`, `bad-quantity`, `not-enough-tokens`, `not-enough-money`, `cannot-store`, `vendor-unreachable`, `not-sold-here`, `player-dead` |
| `sell` | `C_Container.UseContainerItem` at a merchant, `SellCursorItem`, `SellAllJunkItems` | `sold` | `item-gone`, `no-value`, `vendor-will-not-buy`, `vendor-unreachable` |
| `buyback` | `BuybackItem` | `bought` | `empty-slot`, `not-enough-money`, `cannot-store`, `vendor-unreachable` |
| `repair` | `RepairAllItems` with your own money | `repaired` | `nothing-to-repair`, `not-enough-money`, `vendor-unreachable` |
| `train` | `BuyTrainerService` | `learned` | `not-available`, `not-enough-money`, `not-your-trainer`, `trainer-unreachable` |
| `bankslot` | `PurchaseSlot` (Era) | `bought` | `all-owned`, `not-enough-money`, `not-a-banker` |
| `banktab` | `C_Bank.PurchaseBankTab` (Forever) | `bought` | `no-next-tab`, `not-enough-money`, `not-a-banker` |
| `mailsend` | `SendMail` | `sent` | `recipient-not-found`, `to-self`, `not-enough-money`, `wrong-faction`, `recipient-full`, `bad-attachment`, `mailbox-unreachable` |
| `mailtake` | `TakeInboxItem`, `TakeInboxMoney`, `AutoLootMailItem` | `taken` | `no-such-mail`, `not-enough-money`, `cannot-store`, `money-cap`, `mailbox-unreachable` |
| `maildelete`, `mailreturn` | `DeleteInboxItem`, `ReturnInboxItem` | `deleted`, `returned` | `no-such-mail`, `mailbox-unreachable`, and `cod-mail` for a delete |
| `loot` | `LootSlot`, `ConfirmLootSlot` | `taken` | `already-taken`, `cannot-store`, `too-far`, `not-allowed` |
| `questaccept` | `AcceptQuest` | `accepted` | `already-on`, `log-full`, `prereq`, `cannot-store`, `not-offered`, `out-of-reach` |
| `questabandon` | `AbandonQuest` | `abandoned` | `not-on-quest` |
| `questreward` | `GetQuestReward` | `rewarded` | `not-on-quest`, `not-complete`, `missing-items`, `not-enough-money`, `cannot-store`, `giver-unreachable` |
| `gossip` | `C_GossipInfo.SelectOption` | `chosen` | `bad-choice`, `code-missing`, `npc-unreachable`, and `not-enough-money` on Forever |
| `taxi` | `TakeTaxiNode` | `flying` | `busy`, `not-visited`, `not-enough-money`, `flight-master-unreachable` |
| `cast`, `caststart` | `CastSpellByID`, `CastSpellByName`, an action button | `cast`, `started` | `out-of-range`, `too-close`, `line-of-sight`, `not-facing`, `bad-target`, `target-not-dead`, `tapped`, `stronger-buff`, `nothing-to-dispel`, `no-power`, `no-combo-points`, `no-reagents`, `wrong-weapon`, `not-ready`, `cast-in-progress`, `moving`, `not-standing`, `in-combat`, `wrong-stance`, `not-stealthed`, `caster-state`, `caster-dead`, `on-taxi`, `spell-disabled`, `only-above-water`, `only-underwater`, `only-outdoors`, `only-indoors`, `stunned`, `confused`, `fleeing`, `charmed`, `silenced`, `pacified` |
| `castend` | the server, after the cast time | `cast` | `stopped`, `moving`, `line-of-sight`, `bad-target`, `no-power` |
| `interrupt` | `happen("interrupt", { by = guid })` | `interrupted` | `not-casting` |
| `hit` | `happen("hit", { damage = 10 })` | `hit` | `already-dead` |
| `swing` | `happen("swing", { damage = 10 })` | `hit` | `not-attacking`, `casting`, `not-in-range`, `not-facing`, `attack-dead`, `cannot-attack` |
| `kill` | `happen("kill", { name = "Wolf", level = 20 })` | `credited` | `not-credited` |
| `death` | `happen("death", { by = "creature" })` | `died` | `already-dead` |
| `release` | `RepopMe` | `released` | `not-dead`, `no-release` |
| `corpse` | `RetrieveCorpse` | `revived` | `not-a-ghost`, `no-corpse`, `too-soon`, `too-far`, `cannot-revive` |
| `offer` | `happen("offer", { name = "Ann", health = 40 })` | `offered` | `not-dead`, `already-offered` |
| `resurrect` | `AcceptResurrect` | `revived` | `no-offer`, `cannot-revive` |
| `healer` | `C_PlayerInteractionManager.ConfirmationInteraction` at a spirit healer | `revived` | `not-a-ghost`, `healer-unreachable`, `cannot-revive` |
| `auctionquery` | A search, a full scan, or the lists of your own listings and bids | `answered` | `auctioneer-unreachable`, `busy` (Forever) |
| `auctionpost` | `PostAuction` (Era, one request for each stack), `C_AuctionHouse.PostItem`, `PostCommodity` | `posted` | `item-not-found`, `not-enough-money`, `not-tradeable`, `price-too-high`, `bad-duration`, `restricted-account`, `auctioneer-unreachable`, `bid-above-buyout` (Era), `too-many-auctions` (Era), `busy` (Forever) |
| `auctionbid` | `PlaceAuctionBid`, `C_AuctionHouse.PlaceBid` | `bid` | `item-not-found`, `bid-own`, `higher-bid`, `bid-increment`, `not-enough-money`, `restricted-account`, `auctioneer-unreachable`, `bid-too-low` (Era), `busy` (Forever) |
| `auctioncancel` | `CancelAuction`, `C_AuctionHouse.CancelAuction` | `cancelled` | `not-yours`, `not-enough-money`, `auctioneer-unreachable`, `busy` (Forever) |
| `auctionquote` | `C_AuctionHouse.StartCommoditiesPurchase` | `quoted` | `no-quote`, `auctioneer-unreachable`, `busy` |
| `auctionbuy` | `C_AuctionHouse.ConfirmCommoditiesPurchase` | `bought` | `purchase-failed`, `auctioneer-unreachable`, `busy` |
| `auctionend` | `happen("auctionend", { auction = 5 })`: the time of a listing is over | `told` | `item-not-found` |
| `tradeask` | `InitiateTrade` | `asked` | `ignored-silently`, `you-dead`, `you-stunned`, `you-logging-out`, `no-target`, `target-busy`, `target-dead`, `target-stunned`, `target-logging-out`, `wrong-faction`, `too-far` |
| `tradeanswer` | `BeginTrade`, `CancelTrade`: the answer to a request | `answered` | `no-trade` |
| `tradeoffer` | `ClickTradeButton`, `SetTradeMoney` and the other money calls | `offered` | `no-trade`, `trade-cancelled`, `not-enough-money` |
| `tradeaccept` | `AcceptTrade`, `CancelTradeAccept`. The second accept swaps everything | `accepted` | `no-trade`, `offer-changed`, `too-far`, `not-enough-money`, `too-much-gold`, `trade-cancelled`, `no-room`, `partner-no-room`, `too-many-unique`, `partner-too-many-unique` |
| `tradeclose` | `CloseTrade` | `closed` | `no-trade` |
| `groupinvite` | `C_PartyInfo.InviteUnit` | `invited` | `no-such-player`, `wrong-faction`, `ignored`, `target-busy`, `not-leader`, `group-full`, `ignored-silently`, `not-in-instance` (Forever), `invite-restricted` (Forever) |
| `groupanswer` | `AcceptGroup`, `DeclineGroup` | `answered` | `no-invite`, `group-full` |
| `groupleave` | `LeaveParty` | `left` | `not-in-group` |
| `groupremove` | `UninviteUnit` | `removed` | `ignored-silently`, `not-in-group`, `not-leader`, `not-member` |
| `groupleader`, `groupassist`, `groupconvert`, `groupmove`, `grouploot` | `PromoteToLeader`, `PromoteToAssistant`, `DemoteAssistant` and `SetEveryoneIsAssistant`, `ConvertToRaid` and `ConvertToParty`, `SetRaidSubgroup` and `SwapRaidSubgroup`, `SetLootMethod` | `done` | `ignored-silently` |
| `groupready`, `groupreadyanswer` | `DoReadyCheck`, `ConfirmReadyCheck` | `done` | `ignored-silently` |
| `grouponline` | `act("Ann", "grouponline", { online = false })` only | `done` | `ignored-silently` |
| `guildinvite` | `C_GuildInfo.Invite`, `GuildInvite` | `invited` | `not-in-guild`, `target-not-found`, `ignored`, `not-allied`, `target-in-guild`, `target-already-invited`, `no-permission`, `ignored-silently` |
| `guildanswer` | `AcceptGuild`, `DeclineGuild` | `answered` | `not-in-guild`, `ignored-silently` |
| `guildleave` | `C_GuildInfo.Leave` | `left` | `not-in-guild`, `leader-cannot-leave`, `ignored-silently` |
| `guildremove` | `C_GuildInfo.Uninvite`, `C_GuildInfo.RemoveFromGuild` | `removed` | `not-in-guild`, `no-permission`, `not-a-member`, `target-is-leader`, `rank-too-high`, `ignored-silently` |
| `guildrank` | `C_GuildInfo.Promote`, `C_GuildInfo.Demote`, `C_GuildInfo.SetGuildRankOrder` | `done` | `not-in-guild`, `no-permission`, `not-a-member`, `self-target`, `rank-too-high`, `rank-too-low`, `ignored-silently` |
| `guildleader` | `C_GuildInfo.SetLeader` | `done` | `not-in-guild`, `no-permission`, `not-a-member`, `ignored-silently` |
| `guilddisband` | `C_GuildInfo.Disband` | `disbanded` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildmotd`, `guildinfo` | `C_GuildInfo.SetMOTD`, `C_GuildInfo.SetInfoText` | `done` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildnote` | `C_GuildInfo.SetNote` | `done` | `not-in-guild`, `no-permission`, `not-a-member`, `ignored-silently` |
| `guildranks` | `GuildControlAddRank`, `GuildControlDelRank`, `GuildControlSaveRank`, `GuildControlShiftRankUp`, `GuildControlShiftRankDown` | `done` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildtakeover` | `ReplaceGuildMaster` | `done` | `not-in-guild`, `no-permission`, `ignored-silently` |
| `guildroster` | `C_GuildInfo.GuildRoster` | `done` | `not-in-guild`, `ignored-silently` |
| `guildonline` | `act("Ann", "guildonline", { online = false })` only | `done` | `not-in-guild`, `ignored-silently` |
| `chatsend` | `SendChatMessage` | `sent` | `muted`, `player-not-found`, `wrong-faction`, `ignored`, `not-member`, `ignored-silently` |
| `chataddon` | `C_ChatInfo.SendAddonMessage`, `SendAddonMessageLogged` | `sent` | `muted`, `player-not-found`, `not-member`, `ignored-silently` |
| `chatjoin` | `JoinPermanentChannel`, `JoinTemporaryChannel`, `JoinChannelByName` | `joined` | `invalid-name`, `already-member`, `banned`, `wrong-password`, `ignored-silently` |
| `chatleave` | `LeaveChannelByName` | `left` | `not-member`, `ignored-silently` |
| `chatmod` | `ChannelKick`, `ChannelBan`, `ChannelUnban`, `ChannelInvite`, `ChannelModerator`, `ChannelUnmoderator`, `SetChannelOwner`, `SetChannelPassword`, `ChannelToggleAnnouncements` | `done` | `not-member`, `not-moderator`, `not-owner`, `target-not-found`, `not-banned`, `already-member`, `target-banned`, `ignored-silently` |
| `finderlist` | `C_LFGList.CreateListing`, `C_LFGList.UpdateListing` | `listed` | `no-listing`, `ignored-silently` |
| `finderremove` | `C_LFGList.RemoveListing` | `removed` | `no-listing`, `ignored-silently` |
| `finderend` | `happen("finderend", { reason = "timeout" })`: the server ends the listing (or `"full"`) | `removed` | `no-listing`, `ignored-silently` |
| `findersearch` | `C_LFGList.Search` | `found` | `failed`, `ignored-silently` |
| `bgjoin` | `C_PvP.JoinBattlefield` | `queued` | `unknown-battleground`, `in-battleground`, `no-bracket`, `deserter`, `already-queued`, `queues-full`, `not-in-group`, `not-leader` (Forever), `group-too-large`, `member-offline`, `mixed-levels`, `member-queued`, `member-deserter`, `member-queues-full`, `ignored-silently` |
| `bginvite` | `happen("bginvite", { slot = 1, seconds = 60 })`: the battleground is ready | `invited` | `not-queued`, `ignored-silently` |
| `bgexpire` | `happen("bgexpire", { slot = 1 })`, or the time to answer is over | `removed` | `not-invited`, `ignored-silently` |
| `bgenter` | `AcceptBattlefieldPort(1, true)` | `entered` | `not-queued`, `no-invitation`, `expired`, `deserter`, `level-too-high`, `ignored-silently` |
| `bgleave` | `AcceptBattlefieldPort(1, false)` | `left` | `not-queued`, `ignored-silently` |
| `bgexit` | `LeaveBattlefield` | `left` | `not-in-battleground`, `in-combat`, `ignored-silently` |
| `duelask` | `StartDuel` | `asked` | `bad-target`, `out-of-range`, `target-dueling`, `already-dueling`, `no-dueling-here`, `ignored-silently` |
| `duelanswer` | `AcceptDuel` | `accepted` | `no-duel`, `own-challenge`, `already-started`, `ignored-silently` |
| `duelcancel` | `CancelDuel`, `ForfeitDuel` | `ended` | `no-duel`, `ignored-silently` |
| `duelend` | `happen("duelend", { winner = "Ann", fled = true })` | `ended` | `no-duel`, `ignored-silently` |
| `duelrange` | `happen("duelrange", { out = true })`: your player leaves the duel area, or comes back | `told` | `no-duel`, `ignored-silently` |
| `summon` | `happen("summon", { by = "Ann", area = "Orgrimmar" })` | `offered` | `ignored-silently` |
| `summonanswer` | `C_SummonInfo.ConfirmSummon`, `C_SummonInfo.CancelSummon` | `answered` | `no-summon`, `expired`, `player-dead`, `in-combat`, `ignored-silently` |
| `summonarrive` | The arrival after a summon | `arrived` | `ignored-silently` |

### Domain rules and limits

- **Groups.** The other members are yours to play. After `C_PartyInfo.InviteUnit("Ann")`, `ctx.server.act("Ann", "groupanswer", { answer = "yes", unit = { name = "Ann", class = "MAGE", level = 12 } })` joins (or `no`). `act("Ann", "groupinvite", { members = { "Ben" } })` invites your player to Ann's group, and `raid = true` makes it a raid. `act("Ann", "groupleave")`, `groupremove`, `groupleader` and `groupready` do the rest. Without a `name` they mean your player. On Forever the roster is empty first, and the line with `CANCEL_SUMMON` comes 150 ms later (`ctx.server.plan("groupleave", { order = "line-first" })` chooses the other recorded order; Era has no recording). A group set with `ctx.character({ group = ... })` is known to the server, and a new one replaces it. **Not modeled:** lead passing after time offline, invite timeouts, battleground group rules, and `READY_CHECK_CONFIRM` arriving once per raid member of your subgroup.
- **Guilds.** Set the guild of your player with `ctx.character({ guild = ... })`. `act("Ann", "guildinvite", { guild = { name = "Club", ranks = { "Master", "Officer", "Member" } } })` invites a player without a guild. After `C_GuildInfo.Invite("Eve")`, `act("Eve", "guildanswer", { answer = "no" })` answers. `act("Ann", "guildremove")`, `guildrank` with `step = "up"` or `"down"`, and `guildleader` do the rest. Without a `name` they mean your player; without `members` the guild has its leader and your player; without `ranks` it uses the five default ranks. Your player's rights come from the guild fields (`canInvite`, etc.); another member has every right on the first two ranks and none below (the same holds for your player after a rank change). A guild or group set with `ctx.character` replaces the server copy and drops pending requests for the old one. **Not modeled:** charters, bank, event log, roster throttle, per-rank rights, guild renames, or recorded guild event orders.
- **Trade.** Give the unit `player = true`, call `InitiateTrade`, then `ctx.server.act("Ann", "tradeanswer", { answer = "yes" })` (or `no`, `busy`, `ignore`). `act("Ann", "tradeask")` asks your player. `act("Ann", "tradeoffer", { slot = 1, item = { id = 50, name = "Ore", count = 3 }, money = 70 })` changes an offer (`item = false` removes an item). `tradeaccept` (`{ accept = false }` withdraws) and `tradeclose` do the rest. The first acceptor does not hear both accepts; on Forever `TRADE_CLOSED` arrives twice and money later (`ctx.server.plan("tradeaccept", { order = "accepted-first" })` and `plan("tradeclose", { order = "closed-first" })` pick recorded orders; partner close defaults to `closed-first`, assumed). Trade requests keep their order on one connection and enforce partner checks (distance, bound items in slots 1–6). A trade set with `ctx.character({ trade = ... })` is known to the server too. **Not modeled:** range-close on walk away, 60-second request timeout, slot 7 spells, unique items (plan `too-many-unique`), growing offered stacks, and offered-item locks.
- **Auction house.** `ctx.state({ auctions = { open = true, rows = {...} } })` fills the house, and `owner`/`bidder` (Era) or `owned`/`bids` (Forever) hold your rows. From the first request the server owns the house; setting the lists again starts a new house. `ctx.server.act("Ann", "auctionbid", { item = 7, price = 150 })` bids (or buys out without `price`, naming `auction` ID or `item`). On Forever, `act("Ann", "auctionbuy", { item = 8, count = 5 })` buys commodities. Won, expired, cancelled items and outbid money arrive in mail; sale proceeds arrive one hour later (`ctx.advance(3601)`). Era allows one search every 0.3 s and one full scan every 15 minutes; Forever sends one message at a time and is ready 0.3 s after the answer (`ctx.settle()` then `ctx.advance(0.3)`), with the 101st request per minute returning `busy` (full scans excluded). After a lost reply Forever stays busy and an Era post stays open until the window closes. Set `deposits` for exact fees; otherwise deposit is 5% (`depositRate`) of vendor price per 2 hours. **Not modeled:** bag lock before reply, automatic listing expiry, and other players' mail.
- **Gossip, quests, and mail.** Give a gossip option `opens` (a `ctx.character` table) to open a window on reply; `coded = true` needs a code, and `cost` is money on Forever. A quest turn-in needs the quest in `quests` with objectives complete. A lost or rate-limited mail request keeps the mailbox busy until a reload. **Not modeled:** gold cap and buyback list after closing a merchant.
- **Chat, addon messages, and channels.** `SendChatMessage("Hi", "PARTY")` returns `CHAT_MSG_PARTY`; whispers return `CHAT_MSG_WHISPER_INFORM`. `ctx.server.act("Ann", "chatsend", { type = "WHISPER", text = "Hello" })` speaks as another player (`SAY`, `YELL`, `EMOTE`, `WHISPER`, `PARTY`, `RAID`, `RAID_WARNING`, `INSTANCE_CHAT`, `GUILD`, `OFFICER`, or `CHANNEL` with `target`). Targets are online unless marked offline in unit/group/guild state; `afk`/`dnd` units auto-reply. After 11 lines on Era or 10 on Forever within 1 second of each other, the player is muted for 10 seconds. Addon messages require a registered prefix and `ctx.state({ chat = { addonRestricted = false } })`; each prefix has a 10-message bucket refilling 1/s (`AddonMessageThrottle`; whispers outside instances do not count). `act("Ann", "chatjoin", ...)` and `act("Ann", "chatmod", { channel = "Club", what = "kick" })` (`kick`, `ban`, `unban`, `invite`, `owner`, `moderator`, `unmoderator`, `password`, `announce`) act on channels; `ctx.quit()` leaves temporary channels while reloads keep them. **Not modeled:** hardware click for `SAY`/`YELL`/`CHANNEL`, languages, distance, Battle.net, communities, voice, trial accounts, and addon flood limits. A 1.12 server refuses raid lines outside your subgroup, and this server does too.
- **Group finder, battlegrounds, duels, and summons.** `act("Ann", "finderlist", { activities = { 7 }, name = "Go", members = 2 })` and `finderremove` manage another player's listing (`otherFaction = true` needs a cross-faction search; a full group ends your listing). For battlegrounds, seed `pvp.battlegrounds`, join, and call `happen("bginvite")`; invites expire after 80 s on Era / 90 s on Forever (or `seconds`); leaving early grants 15 minutes of Deserter; reloads/logouts preserve active matches. For duels, `act("Ann", "duelask")` and `duelanswer` start the fight 3 s later; 10 s out of bounds, another death, or a far summon ends it. For summons, `location` sets the destination, `far = false` avoids a world reload, and confirmation takes 2.9 s (far) or 0.6 s (near); offers expire after 120 s (or `seconds`). **Not modeled:** combat end on duel, cross-faction group members, other members' queues/Deserter, applicants, roles, match scores, wait times, duel positions, and summoner range/LOS.
- **Shared actions, stock, and lost replies.** `buy`, `auctionbid`, `auctionbuy`, trade, group, guild, chat, `finderlist`/`finderremove`, and `duelask`/`duelanswer`/`duelcancel` support `ctx.server.act`. Limited vendor stock belongs to the vendor (`guid` or `name`); set `numAvailable` and `restock` in seconds. Requests have no timeout, closing a window does not cancel them, and reloads/logouts/character switches preserve in-flight requests per character. Money and items change in server-handled order; items without bag room wait. After a lost or over-limit reply, a dragged merchant item stays on the cursor, and `ctx.reload()` or the next server transaction reconciles money and items.

The rules come from [sheets in plain words](https://github.com/NullStatBonus/wow-checkthat/tree/main/tools/server-rules), not from recordings of the live game. So a test that uses them cannot raise confidence above PARTIAL.

### Order of the events

The order, waits, and repeats of events come from recordings where one exists:

| Client | Flows with recorded orders |
|---|---|
| WoW Forever | `cast`, `caststart`, `castend`, `interrupt`, `hit`, `kill`, `death`, `release`, `corpse`, `buy`, `sell`, `buyback`, `repair`, `train`, `mailtake`, `mailsend`, `questaccept`, `questreward`, `loot`, `taxi`, `groupinvite`, `groupleave`, `groupremove`, `summonarrive`, `tradeaccept`, `tradeclose` |
| Classic Era | `cast`, `kill`, `death`, `release`, `corpse`, `buy`, `sell`, `buyback`, `repair`, `train`, `questaccept`, `questreward`, `loot` |

```lua
for _, order in ipairs({ "experience-late", "removed-first" }) do
    ct.test("counts a turn-in once: " .. order, { level = 9, server = true }, function(ctx)
        -- give the player the quest, then:
        ctx.server.plan("questreward", { order = order })
    end)
end
```

- Events of one reply can arrive more than 200 ms apart. After a purchase on Era, money and item arrive 0.4 s after the loot message. `ctx.advance(seconds)` stops between them; `ctx.settle()` delivers all of them.
- **State in a callback is inferred.** Money, items, XP, and the quest log change right before the first event that reports them. In `mailtake`, `MAIL_SUCCESS` arrives before the item enters the bags. No recording read game functions between events, so `state` is `inferred` in `ctx.server.orders`.
- Money arrives as a total; a later reply that brings money includes pending money from earlier replies and fires `PLAYER_MONEY` once.
- `frames` is `recorded` when the source numbered its frames, and `inferred` when it recorded timestamps only.
- Backpack changes send `BAG_UPDATE` for bag 0 and then container -1 (Era: -2). Other bags send one event.
- After `RepopMe()` the ghost is at a graveyard; `RetrieveCorpse()` returns `too-far` until your test places the player with `ctx.character({ location = { corpse = { inRange = true } } })`.
- Failed requests, lost replies, and unrecorded flows use an assumed order.

## Secret values

On WoW Forever a frame or restricted dungeon unit can answer an addon with a **secret value** (for example, a Blizzard button inside another addon's frame, or a nameplate in a dungeon). An addon that tests, indexes, or compares a secret value without checking `issecretvalue(v)` raises an error. Set `secrets = true` to catch this offline (`ct.API` 11, level 9 or newer). At level 11, `secrets` is enabled automatically on Forever (and disabled on Era).

```lua
ct.test("the walk skips a protected frame", { secrets = true }, function(ctx)
    local other = CreateFrame("Frame", nil, UIParent)
    ctx.secretAnswers(other, "IsVisible", "GetFrameLevel")
    ctx.ns.FindTopWindow() -- fails when it runs "if child:IsVisible() then" without issecretvalue()
end)
```

- **`ctx.secretAnswers(frame, ...)`** marks the listed methods so they return secret values to addon and test code. With no method names, it marks all supported methods on that frame. Pass `false` to clear it. The simulator and Blizzard's own code still read plain values.
- **Supported frame methods (24):** `IsShown`, `IsVisible`, `GetFrameLevel`, `GetFrameStrata`, `GetParent`, `GetChildren`, `GetNumChildren`, `GetRegions`, `GetNumRegions`, `GetAlpha`, `GetEffectiveAlpha`, `GetScale`, `GetEffectiveScale`, `GetID`, `IsToplevel`, `GetAttribute`, `GetName`, `GetObjectType`, `IsObjectType`, `HasScript`, `IsForbidden`, `IsProtected`, `CanChangeProtectedState`, and `IsAnchoringRestricted`.
- **What fails on a secret value.** Boolean tests on a secret boolean (`if`, `elseif`, `while`, `until`, `not`, `and`, `or`), comparisons (`==`, `~=`, `<`, `<=`, `>`, `>=`), arithmetic, `#`, indexing, calling, and storing as a table key. A secret number, string, or table is truthy in a boolean test, and a secret `nil` is falsy. `type` returns the real type. Concatenating a secret string or number with `..`, `string.format`, `string.join`, or `strjoin` is allowed and returns a secret value. The same rules apply to `ctx.character({ secrets = ... })`.
- **Unit identity secrecy (Forever).** At level 11, setting `instance = { type = "party" }` or `"raid"` automatically hides non-group unit identities (`target`, `mouseover`, `nameplate*`, etc.). At any level 9+, `ctx.character({ secrets = { identity = true } })` hides those units anywhere, and `identity = false` keeps them readable inside a dungeon. Functions returning `nil` stay `nil`. In unit chains such as `targettarget`, one hidden unit hides the answer. Only `UnitGUID` and `UnitName` of a nameplate in a dungeon were directly observed in game; raids follow Blizzard's documentation, and battlegrounds stay readable. `UnitClass` hides only the localized name (first return).
  - **Unit identity functions wrapped on Forever:** `UnitClass`, `UnitClassBase`, `UnitCreatureFamily`, `UnitCreatureID`, `UnitCreatureType`, `UnitFullName`, `UnitGUID`, `UnitGroupRolesAssigned`, `UnitGroupRolesAssignedEnum`, `UnitHasEffectivelyTankAura`, `UnitHonorLevel`, `UnitInRaid`, `UnitIsGroupAssistant`, `UnitIsGroupLeader`, `UnitIsPVP`, `UnitIsRaidOfficer`, `UnitLeadsAnyGroup`, `UnitName`, `UnitNameUnmodified`, `UnitOwnerGUID`, `UnitPVPName`, `UnitPhaseReason`, `UnitRace`, `UnitResistance`, `UnitSex`, `UnitSexBase`, `UnitGetAvailableRoles`, `GetUnitName`, `UnitIsOwnerOrControllerOfUnit`, `UnitNameFromGUID`, `UnitTokenFromGUID`, `C_ScenarioInfo.GetUnitCriteriaProgressValues`, `C_SpecializationInfo.GetInspectSpecialization`, and `GetInspectSpecialization`.
  - **Secret GUID lookup functions:** `UnitTokenFromGUID`, `UnitNameFromGUID`, `UnitClassFromGUID`, and `GetPlayerInfoByGUID` accept a secret GUID and return secret results.
  - Other unit secret flags in `ctx.character({ secrets = { ... } })`: `all`, `identity`, `auras`, `health`, `power`, `casts`, `stats`, `threat`, and `totems`. Tooltips, combat log, `UNIT_DIED`, and `PARTY_KILL` still show plain names in the simulator.
- **Classic Era caveat.** Era has no secret frame answers. Always pass `secrets = true` in the test options on dual-client tests so `ctx.secretAnswers` does nothing on Era and returns `false` (at level 11, `secrets` defaults to `true` on Forever and `false` on Era, so calling `ctx.secretAnswers` without `secrets = true` raises on Era).
- **Limits.** Secret-operation checks instrument addon Lua files, XML scripts, and `loadstring` chunks, not the test file itself (use `issecretvalue` inside test assertions). Setters such as `SetAlpha` or `SetShown` do not yet enforce game rules for secret arguments. A function ending in a tail call `return frame:IsVisible()` inherits its caller's trust level. Only the boolean-test error text matches the game verbatim.

## Unmockable functions and script limits

- **Unmockable functions.** From offline level 5, you can mock any function on the target client's surface except Lua standard built-ins (`loadstring`, `pcall`, `string.format`, `strsub`, etc.) and the fake client's own core primitives: `CreateFrame`, `hooksecurefunc`, `issecurevariable`, `issecure`, `securecall`, `securecallfunction`, `secureexecuterange`, `forceinsecure`, `InCombatLockdown`, `RunScript`, `seterrorhandler`, `geterrorhandler`, and `C_Timer.*`. Mocking a disallowed function or a function missing on the target client fails the load step.
- **Per-test timeout.** Each test (including its addon load) stops and fails after **300 seconds** on a client. Set `CT_TEST_TIMEOUT` in seconds to raise or lower it (for example `CT_TEST_TIMEOUT=900`). In the default prepared-client mode, a timed-out or crashed test keeps its failure without re-running, and other tests in the file continue; if the runner itself hangs for `CT_TEST_TIMEOUT + 60` seconds with no test starting or finishing, `ct test` stops it and names `CT_ZYGOTE=0`. In files running outside the prepared client (for example files using `io`, `os`, or `ffi`), a crash or timeout stops the rest of that file.
- **Script instruction budget.** Event handlers, timers, `ctx.slash`, `ctx.entry`, and `ctx.run` callbacks run under a budget of **100,000,000 units** (`"script ran too long"`). At level 9 and up in `ct test`, CheckThat counts only Lua instructions executed by your addon and Blizzard UI code it calls (skipping fake-client internals). Levels 7–8 and `ct offline` charge 20 units per call after the first 2 million instructions.
