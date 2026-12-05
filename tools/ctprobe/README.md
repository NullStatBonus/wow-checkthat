# CTProbe

A development addon that calls the game and saves what it answers. Plan authors use `/ctp record <call>` to record a call their addon reads, for offline mocks ([Record your own calls](../../docs/offline-and-recordings.md#record-your-own-calls)). The maintainer also uses it to measure the client behaviour that `tests/harness.lua` models; those results go in `docs/contracts.md` and `tools/recordings/`.

It ships in the skill bundle, the plugin and the toolkit zip (`ct/tools/ctprobe/CTProbe`), beside `!CTEarly`, the load-order probe below. It is not on CurseForge or Wago.

Install by copying the `CTProbe` folder into the game's `Interface/AddOns` folder, on Classic Era and on WoW Forever. It writes `CTProbeDB` to `WTF/Account/<account>/SavedVariables/CTProbe.lua` at `/reload` or logout. Turn recorded calls into a recording file with `ct recordings --src "<that CTProbe.lua>" -o recordings --merge`. The log is in `CTProbeDB.log`.

| Command | Issue | What it measures |
|---|---|---|
| (always on) `/ctp life` | 163 | Every lifecycle event in order with its arguments and `IsLoggedIn()`: ADDON_LOADED, VARIABLES_LOADED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD, PLAYER_LEAVING_WORLD, PLAYER_LOGOUT, ADDONS_UNLOADING, SPELLS_CHANGED. Log in, `/reload`, then log out. The first line says whether `CTProbeDB` exists at file scope. |
| `/ctp tooltip` | 151 | Whether the `OnTooltipSetItem` script hook, the `TooltipDataProcessor` post call, both or neither fire for an item tooltip; whether GameTooltip is shown after SetOwner, SetText and AddLine. |
| `/ctp taint hook`, `/ctp taint hookerror` | 154 | Whether `hooksecurefunc` taints the name it hooks, whether the hook gets the call's arguments, and whether a throwing hook changes what the original returns. |
| `/ctp taint on` | 154 | Replaces `GetMoney`. Open a vendor and buy, out of combat and in combat: the `ADDON_ACTION_BLOCKED` lines show whether a tainted global blocks a protected action. `/ctp taint off` puts it back. |
| `/ctp budget` (`force`) | 190 | How long a plain loop and a loop with a call each turn run in doubling sizes, until the next stage would pass 4 s (30 s with `force`: the game may freeze that long), or the game stops the script. The log gives the rates and the cost of a call in loop turns. |
| `/ctp record` | 153 | What a list of read-only calls returns, in `CTProbeDB.fixtures`. Money, item counts, names and the realm are recorded by type only. It also asks the client for two candidate items (an armor and a weapon) and records them when they arrive. |
| `/ctp record <call>` | 214 | One call you name, such as `/ctp record GetSpellInfo(133)`. The name must start with Get, Is, Has, Can or Num, or be a Unit read; `GetQuestReward` is refused. Arguments are literal values, never code. A call on a player unit, or one whose returns hold the character's name, realm, GUID or money, is recorded by type only. A later `/ctp record` keeps it. |
| `/ctp record status` | 240 | Names the scenes recorded and those still waiting. |
| `/ctp record arm <scenes>` | 240 | Arms only the named scenes (`gear merchant class trainer auction browse itemsearch commodity`), for a run that confirms a few entries. |
| `/ctp record arm` | 231, 240 | Waits for two vendors, two trainers and an auction list, and records each window's item count and first rows once (`window` tag in `CTProbeDB.fixtures`). A vendor that sells armor or weapons fills the `gear` scene and another vendor the plain one; a class trainer fills the `class` scene (ten rows, for the ranks) and a profession trainer the plain one. A second scene's labels start with its name (`gear:GetMerchantItemInfo(1)`). One opening of a window fills one scene: close it and open the next vendor or trainer. Each vendor and trainer also records `GetMoney` with its value (`gear:GetMoney()`), and each vendor row's item its `GetItemInfo` and `C_Item.GetItemInfo`. Run `/ctp record` first. Open the windows, search the auction house, then `/reload`. It calls only read-only functions, never one that buys or bids. |
| `/ctp taint run`, `now`, `build` | 98 | The v2 probes. |
| (always on) `/ctp measure` | 298 | Says what `CTProbeDB.measure` holds and what still waits for you. At load and login it reads new-frame defaults (`GetAlpha`, `GetScale`, `GetID`, `GetChecked`, `GetValue`, a font string's colour), `IsEventRegistered` after `RegisterAllEvents`, `C_AddOns.IsAddOnLoaded("CTProbe")` at file scope, ADDON_LOADED and PLAYER_LOGIN, `C_AddOns.GetAddOnMetadata` for other TOC keys and an unknown addon, `GenerateHexColor`, `RAID_CLASS_COLORS`' methods and `Click` on a hidden button. It reads which `CHAT_MSG_` events `ChatFrame1` is registered for at PLAYER_LOGIN, after the first UPDATE_CHAT_WINDOWS (when `ChatFrame1` registers them, per your chat tab settings) and at each `/ctp measure`, with the time of each. It also records, by event name only, whether `ChatFrame1` or the probe sees a chat event first (one chat line, from a frame made after the first UPDATE_CHAT_WINDOWS), the order of PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED and a `[combat]` state driver with `InCombatLockdown()` (one combat), and `MODIFIER_STATE_CHANGED`'s payload with `[mod:shift]` and `[mod:lshift]` drivers (eight key changes). |
| `/ctp item <id>` (`request`, `continue`) | 298 | Asks for an item the client may not have in one way per run: `GetItemInfo` alone, `C_Item.RequestLoadItemDataByID` alone (`request`), or `Item:CreateFromItemID(id):ContinueOnItemLoad` alone (`continue`). It records `C_Item.IsItemDataCachedByID` before, the first `GetItemInfo` answer, each `GET_ITEM_INFO_RECEIVED` and `ITEM_DATA_LOAD_RESULT` for the id with its payload, seconds and frames since the ask, and when `ContinueOnItemLoad` calls back. 5 s later it reads the cache flag again; a `request` run then requests the item again, now with its data, for 2 s. The runs stay in `CTProbeDB.measure.items` across reloads. |
| `/ctp tooltip scan` (`<id>`) | 298 | A private `GameTooltipTemplate` tooltip owned by `WorldFrame` with `ANCHOR_NONE`: how many `TextLeftN` and `TextRightN` exist before use, which calls fire `OnTooltipCleared` (`SetOwner`, `SetText`, `AddLine`, `ClearLines`, `Show`, `Hide`, `SetHyperlink`, `SetItemByID`), the right text after a single line, `GetItem`'s answers (also for a link with its own name, read on a cleared tooltip; a refused link is a failed step), and the default text colour. Item 6948 by default. |

## Measure the fake client's guesses (#298, #286)

One session per client, Era and Forever. Install `CTProbe` and `!CTEarly` (both folders), with CheckThat and no other addon.

1. Log in. Chat shows `measure: v13 automatic readings done` and the `!CTEarly` line. Readings that wait for an action (combat, Shift, chat order, tooltip) are kept once complete, so a relog does not lose them.
2. Type `/ctp item 13262`, wait 6 seconds.
3. Type `/ctp item 17782 request`, wait 8 seconds.
4. Type `/ctp item 18563 continue`, wait 6 seconds.
5. Type `/ctp tooltip scan`.
6. Press and release Shift four times.
7. Attack a weak creature, then leave combat and wait 3 seconds.
8. Wait for any chat line (guild, a channel, or type `/played`).
9. Type `/ctp measure`. It should say `waiting for: nothing`.
10. Type `/reload`, then `/ctp item 13262` again: the run shows whether the item's data stayed across the reload. Wait 6 seconds.
11. Log out. Copy `CTProbe.lua` and `!CTEarly.lua` from `WTF/Account/<account>/SavedVariables`.

The three items (Corrupted Ashbringer, Talisman of Binding Shard, Bindings of the Windseeker) are rarely seen, so the client is unlikely to have their data. It keeps item data on disk: when a run says `cached before true`, the measurement does not count; repeat it with another rarely seen item.

**CTProbeGameType (#406).** A companion addon with one tiny file per `[AllowLoadGameType]` value (`standard`, `forever`, `camelot`, `mainline`, `classic`, `vanilla`, `tbc`, `wrath`, `cata`, `mists`, an unknown name) and one `[ExcludeLoadGameType standard]` file, each setting `CTProbeGameTypes[name]`. Copy the `CTProbeGameType` folder beside `CTProbe` on Era and on Forever (the `_Vanilla` and `_Camelot` TOCs pick the client). CTProbe v14 saves the names that loaded in `CTProbeDB.measure.gameTypes.loaded`. Turn it off before a census.

**!CTEarly (#286).** A second probe addon whose name sorts before CheckThat both ways. It embeds LibStub and AceAddon-3.0 (CheckThat's copies) and answers both load orders in one login. Its first file makes a frame before AceAddon's frame exists, the TOC then loads the libraries (AceAddon makes its frame, or reuses one: `AceAddon.frame = AceAddon.frame or CreateFrame(...)`, and CheckThat's copy of the same version does not run again), and its last file makes a second frame. `CTEarlyDB.runs` records, for each frame, whether the `CheckThat` global exists when `ADDON_LOADED("CheckThat")` reaches it (`frames.before`, `frames.after`), on the next frame and at PLAYER_LOGIN, and whether AceAddon's frame existed before its libraries loaded (`fileScope.aceFrame`). Turn `!CTEarly` off before a census.

`tests/test_ctprobe.lua` runs every command in the fake client, so the probe itself is tested; it does not test what the game answers. `../wow-ctprobe/CTProbe` is an installed copy: copy the folder again after a change.

## Harvest game data for level 8 (#373)

Game data that is the same for every player, which the fake client's level 8 answers from. Run on Era and on Forever, with only CTProbe loaded:

1. `/ctp harvest maps`. Chat says how many maps it read.
2. `/ctp harvest spells 1 60000` (Forever reaches higher ids; `/ctp harvest spells 60001 500000` there). It reads 500 ids a frame; `/ctp harvest status` says how far it got.
3. `/reload` and log out, then `ct recordings --src <CTProbe.lua>`. In a checkout it writes `tools/recordings/<client>-maps.json` and `<client>-spells.json`; review the size and open a pull request. An addon author can pass `-o MyAddon/recordings` and name that folder in `offline.recordings` or `ct test --recordings`.

Nothing personal is read: map names, types, parents, instances and world rectangles, and spell names and icons.

## Versions

v2 measured the combat state driver, anchoring protected frames and taint from a replaced global (issue 98). v3 adds the measurements the offline fake client still lacks. v4 adds armed window capture. v5 records two of each window (a gear vendor, a class trainer), money and item info beside them, and auction links (#240). v7 lets the last update of an opening win, skips trainer header rows, records the trainer's kind and filter, waits for complete auction rows, clears old window rows at arm, and adds `/ctp record status`. v8 keeps table returns three levels deep, stores table arguments, and records Forever's auction house (`browse`, `itemsearch`, `commodity`) (#234). v9 adds `/ctp record <call>` (#214). v10 adds `/ctp measure`, `/ctp item`, `/ctp tooltip scan` and the automatic readings of the level 7 guesses (#298), and `!CTEarly` (#286), which embeds LibStub and AceAddon-3.0 to time both load orders in one login. v11 keeps the completed combat, Shift, chat order and tooltip readings across a relog; the #298 sessions ran it. v12 records a `CHAT_MSG_` event that `ChatFrame1` does not get as `false` in `measure.chat.registered`: v11 wrote `"error"` for it, as for a call that failed. v14 reads `C_AddOns.GetAddOnMetadata` for each TOC field of CheckThat (`measure.addons.checkThat`: Title, Notes, Author, Version, Interface, SavedVariables, OptionalDeps, Category, Group, IconTexture, `X-` fields and a field that does not exist) and `ChatFrame1:GetObjectType()` with its `SetFont` (`measure.chatFrame`) (#393). v14 also records in `measure` whether an `After(0)` made inside an `After(0)` callback or an `OnUpdate` handler runs in the same frame (`timers`, #388), the exact `debugstack(1, 5, 5)` and `debugstack(1, 1, 0)` text from a nested call (`debugstack`, #389), and what `<Font name="CTProbeVirtualFont" inherits="GameFontNormal" virtual="true"/>` in `CTProbeFont.xml` makes (`virtualFont`, #390). v13 adds `/ctp harvest maps` and `/ctp harvest spells <first> <last>` (#373).
