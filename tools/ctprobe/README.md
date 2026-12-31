# CTProbe

**To refresh the evidence after a patch, use [CTJournal](../../docs/maintaining.md#the-lasting-probe).** It starts by itself and needs no commands. The commands below stay for single measurements.

**Do not run the withdrawn 485-query inventory.** A native call crashed Classic Era build 71313. The restored inventory uses the earlier 352 queries. No repeat capture is requested. See [inventory safety](../../docs/maintaining.md#single-session-inventory).

A development addon that calls the game and saves what it answers. Plan authors use `/ctp record <call>` to record a call their addon reads, for offline mocks ([Record your own calls](../../docs/offline-and-recordings.md#record-what-your-addon-needs)). The maintainer also uses it to measure the client behaviour that `tests/harness.lua` models; those results go in `docs/contracts.md` and `tools/recordings/`.

**This folder contains the full research probe.** The skill, plugin and toolkit ship a [smaller author recorder](author/README.md) at `ct/tools/ctprobe/CTProbe`. Install either variant as `CTProbe`. The six loader companions stay in this repository for targeted calibration. Neither probe ships with the player addon.

Install by copying the `CTProbe` folder into the game's `Interface/AddOns` folder, on Classic Era and on WoW Forever. It writes `CTProbeDB` to `WTF/Account/<account>/SavedVariables/CTProbe.lua` at `/reload` or logout. Turn recorded calls into a recording file with `ct recordings --src "<that CTProbe.lua>" -o recordings --merge`. The log is in `CTProbeDB.log`.

| Command | Issue | What it measures |
|---|---|---|
| `/ctp quick` | #899 | One build-specific diagnostic for fresh button and check button offsets, unstyled font heights, empty HTML height and an edit box cursor after six setters. Run once outside combat on each client. Wait for `quick: complete`, then `/reload`. No companions or watch mode needed. |
| `/ctp inventory` | 680 | Run the [single-session checklist](../../docs/maintaining.md#single-session-inventory). The command checks a fixed catalog outside combat. Use `/ctp inventory status` for progress, `stop` to cancel, or `refresh` to replace a completed snapshot after a new scan finishes. |
| `/ctp tablecheck` | 869 | Out of combat, check six frozen-table operations on temporary probe tables. Wait for `tablecheck:` and use `/reload` to save. [Compare the results](../../docs/maintaining.md#compare-table-key-access). |
| `/ctp tablekeys` | 971 | Disabled. Earlier versions could trigger forbidden-action dialogs on Forever. |
| `/ctp behavior` | 494 | Programmatic button callbacks, movement anchor, edit callbacks and whether insertion changed the text. After `/reload`, compare the saved file with `ct behavior --src "<path to CTProbe.lua>"`. Exit 0 means agreement on the same build, 1 reports differing fields, 2 means incomplete, incompatible or unreadable evidence. This does not measure physical input or visible placement. |
| (always on) `/ctp life` | 163 | Every lifecycle event in order with its arguments and `IsLoggedIn()`: ADDON_LOADED, VARIABLES_LOADED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD, PLAYER_LEAVING_WORLD, PLAYER_LOGOUT, ADDONS_UNLOADING, SPELLS_CHANGED. Log in, `/reload`, then log out. The first line says whether `CTProbeDB` exists at file scope. |
| `/ctp tooltip` | 151 | Whether the `OnTooltipSetItem` script hook, the `TooltipDataProcessor` post call, both or neither fire for an item tooltip; whether GameTooltip is shown after SetOwner, SetText and AddLine. |
| `/ctp taint hook`, `/ctp taint hookerror` | 154 | Whether `hooksecurefunc` taints the name it hooks, whether the hook gets the call's arguments, and whether a throwing hook changes what the original returns. |
| `/ctp taint on` | 154 | Replaces `GetMoney`. Open a vendor and buy, out of combat and in combat: the `ADDON_ACTION_BLOCKED` lines show whether a tainted global blocks a protected action. `/ctp taint off` puts it back. |
| `/ctp budget` (`force`) | 190 | How long a plain loop and a loop with a call each turn run in doubling sizes, until the next stage would pass 4 s (30 s with `force`: the game may freeze that long), or the game stops the script. The log gives the rates and the cost of a call in loop turns. |
| `/ctp record` | 153 | What a list of read-only calls returns, in `CTProbeDB.fixtures`. Fixed green, black and HSV samples check the hue scale, gray hue and lightness. Money, item counts, names and the realm are recorded by type only. It also asks the client for two candidate items (an armor and a weapon) and records them when they arrive. |
| `/ctp record <call>` | 214 | One call you name, such as `/ctp record GetSpellInfo(133)`. The name must start with Get, Is, Has, Can or Num, or be a Unit read; `GetQuestReward` is refused. Arguments are literal values, never code. A call on a player unit, or one whose returns hold the character's name, realm, GUID or money, is recorded by type only. A later `/ctp record` keeps it. |
| `/ctp record status` | 240 | Names the scenes recorded and those still waiting. |
| `/ctp evidence on`, `/ctp evidence`, `/ctp evidence off` | 989 | Start one workflow observation window, show status or stop. Includes the passive event listener. |
| `/ctp eventtypes on`, `/ctp eventtypes`, `/ctp eventtypes off` | 958 | Listen for selected events during this session, show counts or stop. A reload saves and stops the listener. |
| `/ctp record arm <scenes>` | 240 | Arms only the named scenes (`gear merchant class trainer auction browse itemsearch commodity`), for a run that confirms a few entries. |
| `/ctp record arm` | 231, 240 | Waits for two vendors, two trainers and an auction list, and records each window's item count and first rows once (`window` tag in `CTProbeDB.fixtures`). A vendor that sells armor or weapons fills the `gear` scene and another vendor the plain one; a class trainer fills the `class` scene (ten rows, for the ranks) and a profession trainer the plain one. A second scene's labels start with its name (`gear:GetMerchantItemInfo(1)`). One opening of a window fills one scene: close it and open the next vendor or trainer. Each vendor and trainer also records `GetMoney` with its value (`gear:GetMoney()`), and each vendor row's item its `GetItemInfo` and `C_Item.GetItemInfo`. Run `/ctp record` first. Open the windows, search the auction house, then `/reload`. It calls only read-only functions, never one that buys or bids. |
| `/ctp shapes` | — | What about 150 of the most-used undocumented read-only functions (`GetInventoryItemLink`, `UnitClassification` and the like) return. It calls each with a few fixed argument lists (none, `player`, `target`, 1, 0, 1 and 1, the 19 equipment slots, bag 0 slot 1) a few calls a frame, and keeps only the count and the Lua type of each return in `CTProbeDB.shapes` (a boolean as `true` or `false`): never a string, number, link or name. Chat says `shapes: N functions recorded; /reload to save`. Then `ct.py shapes --src <CTProbe.lua>` merges it into `tools/clients/measured-shapes.json`. |
| `/ctp finish` | 900, 928 | [One collection per client](finish.md). Compare same-frame inventory state. Forever also samples map, bag, spell, equipment and game rule inputs. Wait for `finish: done` and reload. |
| `/ctp values refresh`, `/ctp values next` | 900 | Forever only. Refresh previously answered argument lists for functions missing on this build. Stay out of combat. Wait for `values refresh: done` and reload. Use `next` for one batch of at most 60 functions per save. |
| `/ctp values` | — | What about 650 read-only game functions return on your character (CTProbe v16): the Get, Is, Has, Can, Num and Unit reads that addons use most and the fake client still answers with a typed or a chosen value (`UnitArmor`, `GetUnitSpeed`, `IsMounted`, `C_Item.GetItemInfoInstant`). The list is fixed in `CTProbe.lua` and holds no function that acts. Each is called with a few fixed argument lists (none, a unit token, 0 to 2, ids of a few spells, items and maps, slots 1 to 19, a bag and slot, aura filters, a GUID, a few CVar names), 20 calls a frame, and `CTProbeDB.values[build][name][arguments]` keeps the count and the values. Numbers, booleans and nil and tables of them are kept. A string is kept only when the game writes it: a GUID (as `Player-0-00000000`), an enum token such as `WARRIOR`, a colour code, a game file path, or a global string, class name or harvested name that is not the name of a unit in use, the realm, the guild or the BattleTag. Every other string is `{ redacted = true, len = n }`, so no name, chat or mail is saved. A table key that is not a field name drops its entry; a function, a table that is too deep or large, or a number that is not finite makes the template `{ err = true }`. `ct values --src <CTProbe.lua>` re-checks it all (the function list, the argument lists, every string against the census, maps and spells of the client) and merges it into `tools/clients/measured-values.json`. At level 9 the fake client answers those functions with the measured values (`tests/fake_measured.lua`). |
| `/ctp collect` | — | CTProbe v17, in parts since v18: runs every reading below in order, a few calls a frame, so a few commands fill the files `ct recordings`, `ct shapes` and `ct values` read. WoW writes the saved variables only at `/reload` or logout, so v18 stops after each part (one bounded batch) and asks for a `/reload`: `collect: part N of M saved in memory; type /reload, then /ctp collect (K parts left)`. A whole run is at most 10 parts on Forever and 5 on Era, and each stop line says how many parts are left (`collect: part 3 of 9 saved in memory; type /reload, then /ctp collect (6 parts left)`). The parts: items in parts of 100000 ids (the first part also runs the measure status, maps, widgets and atlases); spells in parts of 250000 ids; spell flags in parts of 100000 spells; the shapes (with the item classes and traits in front); the values. The harvests come first so the names they save are strings the game writes and values keeps them. On Forever the traits stage calls the documented `C_ClassTalents.InitializeViewLoadout(specID, maxLevel)` for each spec, which fills the view configuration without showing a frame. If node data is still empty, one chat line asks you to open the talent window once (press N) and close it; the stage then waits (up to five minutes) and goes on. It reads only, so it is safe in a city; in combat it prints `collect: paused in combat` and goes on when combat ends. After a `/reload`, `/ctp collect` goes on at the next part; a part that was running when the game reloaded starts again, and nothing starts by itself at login. The state is in `CTProbeDB.collect` (`stage`, `pos`, `part`). `/ctp collect status` names the parts saved, the next part and what is saved (counts of maps, items, spells, spell flags and atlases); `stop`; `reset` (start over). On Forever (interface 16000 and up) the shapes stage is skipped (`collect: shapes skipped on this client`), the traits stage ends its part, and the values stage reads only a fixed list of 38 functions in parts of 10, each merged into `CTProbeDB.values`; `/ctp collect status` names the functions of the next values part, so a crash can be traced to them. The last part ends with `collect: done; /reload to save`. The id ranges are the constants `COLLECT_RANGE` in `CTProbe.lua` (Era: items to 60000, spells to 100000; Forever: items to 260000, spells to 500000). Harvested rows (items, spells, spell flags, atlases, instant item rows) are saved as one string each (JSON text), so the file has far fewer constants; `ct recordings` reads them and the v17 tables. On Forever an item scan asks for at most 20 items a frame and waits while more than 100 requests are unanswered (a v17 run crashed the game there). |
| `/ctp harvest atlases` | — | The client's answer for each atlas name in `AtlasNames.lua` (generated by `tools/ctprobe/gen_atlas_names.py` from Blizzard UI source, including tiled names that start with `_`): width, height, raw size, the four texture coordinates, the tiling flags, the file id and the file name, in `CTProbeDB.harvest.atlases`. An unknown name has no entry. A file name that is not a game path is dropped. `ct recordings` writes `<client>-atlases.json`. |
| `/ctp harvest traits` | — | The static talent data: on Era each tab and talent (name, icon, tier, column, max rank, prerequisites); on Forever each class and spec with its tree id, node ids, and the node, entry and definition fields from the view configuration. It never copies the points you spent, a rank, a loadout or a config name. `<client>-traits.json` |
| `/ctp harvest itemclasses` | — | The names of the item classes and subclasses (`GetItemClassInfo`, `GetItemSubClassInfo`). `<client>-itemclasses.json` |
| `/ctp harvest items <first> <last>` (v17) | — | Also records the maximum stack size, how many values `GetItemInfo` returns and which are nil, the family, the stats, the item spell, whether the idle character can use it, the set, whether it is a keystone, and for an id with no item info the seven values of `GetItemInfoInstant` (`CTProbeDB.harvest.itemsInstant`). It never reads an owner, a GUID, a unique or suffix id, a random enchant, or a bound or locked state. |
| `/ctp harvest spellflags <first> <last>` | — | For each harvested spell id in the range: passive, harmful, helpful, range, auto repeat, important, usable and no mana (the idle character), rank text, description (the text the client returns), base cooldown and global cooldown, power costs, the most aura stacks, and the type of the cast count (never the count: it depends on your bags). It also saves the school names for masks 1 to 127. `<client>-spellflags.json` |
| `/ctp measure widgets` | — | Nine sections in `CTProbeDB.measure.widgets`: new-frame mouse and keyboard defaults for eight frame types; frame level and strata under UIParent and under a level 7 DIALOG parent, and after the parent changes; the texture getters of Button, CheckButton, Slider and StatusBar; font string width, height, lines, unbounded width and letters at sizes 10, 12 and 20, and word wrap at width 60; the corners, centre and anchoring of a scale 2 frame, one anchored to it, an unanchored frame and UIParent, read at once and a moment later; the cursor sections (booleans only: the cursor position is never saved); IsForbidden, HasSecretValues, CanBeAccessedInContext and IsAnchoringRestricted on an addon frame and GameTooltip from addon code and through securecall; PlayerModel display and model ids across SetDisplayInfo, SetModel and ClearModel; SimpleHTML content height. Values are numbers, booleans and enum tokens. `<client>-widgets.json` |
| `/ctp taint run`, `now`, `build` | 98 | The v2 probes. |
| (always on) `/ctp measure` | 298 | Says what `CTProbeDB.measure` holds and what still waits for you. At load and login it reads new-frame defaults (`GetAlpha`, `GetScale`, `GetID`, `GetChecked`, `GetValue`, a font string's colour), `IsEventRegistered` after `RegisterAllEvents`, `C_AddOns.IsAddOnLoaded("CTProbe")` at file scope, ADDON_LOADED and PLAYER_LOGIN, `C_AddOns.GetAddOnMetadata` for other TOC keys and an unknown addon, `GenerateHexColor`, `RAID_CLASS_COLORS`' methods and `Click` on a hidden button. It reads which `CHAT_MSG_` events `ChatFrame1` is registered for at PLAYER_LOGIN, after the first UPDATE_CHAT_WINDOWS (when `ChatFrame1` registers them, per your chat tab settings) and at each `/ctp measure`, with the time of each. It also records, by event name only, whether `ChatFrame1` or the probe sees a chat event first (one chat line, from a frame made after the first UPDATE_CHAT_WINDOWS), the order of PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED and a `[combat]` state driver with `InCombatLockdown()` (one combat), and `MODIFIER_STATE_CHANGED`'s payload with `[mod:shift]` and `[mod:lshift]` drivers (eight key changes). |
| `/ctp item <id>` (`request`, `continue`) | 298 | Asks for an item the client may not have in one way per run: `GetItemInfo` alone, `C_Item.RequestLoadItemDataByID` alone (`request`), or `Item:CreateFromItemID(id):ContinueOnItemLoad` alone (`continue`). It records `C_Item.IsItemDataCachedByID` before, the first `GetItemInfo` answer, each `GET_ITEM_INFO_RECEIVED` and `ITEM_DATA_LOAD_RESULT` for the id with its payload, seconds and frames since the ask, and when `ContinueOnItemLoad` calls back. 5 s later it reads the cache flag again; a `request` run then requests the item again, now with its data, for 2 s. The runs stay in `CTProbeDB.measure.items` across reloads. |
| `/ctp gaps baseline`, `/ctp gaps starter` | 900 | [Focused Forever refresh](forever-refresh.md). Read up to 24 baseline groups or five level 1 groups at one per second. Use `/ctp gaps stop` to pause. |
| `/ctp gaps catalogs`, `/ctp gaps widgets`, `/ctp gaps timing` | 900 | Run one [Forever group](forever-refresh.md) at a time. Stop discards pending results. Reload after a timeout. |
| `/ctp gaps companions` | 900 | Keep CTProbeLoD checked for this character. The command loads it on demand. Repeat after reload if prompted. |
| `/ctp gaps slots`, `/ctp gaps links` | 900 | Check empty action and spellbook slots, plus a Hearthstone in backpack slot 1 if present. Run links separately at level 10 for 18 fixed items. |
| `/ctp gaps helpers` | 900 | Check Lua helper results. The probe handles its own intentional error and forwards unrelated messages. |
| `/ctp gaps contracts`, `/ctp gaps templates` | 900 | Read frame protection, explicit widget outcomes or previously rejected template names. See [Forever refresh](forever-refresh.md) for limits. |
| `/ctp gaps controls`, `/ctp gaps panel` | 900 | Close other menus and panels first. Each command checks its own UI separately. |
| `/ctp gaps editmode` | 900 | Start with Edit Mode closed. Open it manually within 60 seconds. The probe reads stock previews. |
| `/ctp gaps cache`, `/ctp gaps tooltip` | 900 | Separately check failed requests and anonymous tooltip shapes. The latter needs equipped gear, backpack items and a helpful effect. |
| `/ctp gaps bindings` | 900 | Read a level 1 binding profile. Use only with default keys. |
| `/ctp gaps character` | 900 | Read player stats, specialization data and bag item flags, one group per second. |
| `/ctp gaps play` | 900 | Switch to item moves, casts, auras, four public chat shapes, hover, map and empty chat box observations until reload or `/ctp gaps off`. C7 reports missing chat types, the first missed event per type (including reader failures) and successful readings. Reload ends play mode. The empty chat box test inserts and removes a link without sending it. Follow the [guide](forever-refresh.md). |
| `/ctp gaps watch` | 900 | Switch from general scenes to seven focused groups until reload or `/ctp gaps off`. Watch mode turns C7 off. U6 checks the current target for a friendly NPC diagnostic when watch starts. It reports each result or reason once per watch. Only a target change can supply a new U6 calibration scene. A new login requires a new watch. Chat distinguishes a quest window, a conversation with quests and dialogue choices, and a saved quest-only menu. |
| `/ctp gaps items` | 900 | On Forever 1.60.1 builds 71346 and 71427, refresh only the 20,294 full item IDs in the bundled recording. Each batch reads up to eight IDs. Chat shows progress every 15 seconds during scanning and when combat pauses or resumes the scan. Type `/ctp gaps` during the scan for the count and any pending item. Combat pauses the scan. Use `/ctp gaps stop` to pause, then `/reload` to save. Repeat the command on the same build to resume. |
| `/ctp gaps nodes` | 900 | On Forever outside combat, read the current class's specialization mappings and ordered node IDs. This manual S4 reader skips view configurations, node details, entries and definitions. |
| `/ctp gaps selection` | 900 | On Forever outside combat, record the two-direction selection capture used by `ct gaps --selection-pair`. |
| `/ctp gaps` (`on`, `off`, `idle`, `fresh`, `read <id>`) | 424 | CTProbe v19: the readiness report. It says how many of this client's gaps (`tools/ctprobe/gaps.json`) are collected, which gaps still wait for each session step, which gaps the CheckThat self-test plan covers, and which functions a run skipped after a crash. `on` and `off` turn the scene readers on and off (the first v19 `/ctp collect` turns them on); `idle` runs the idle readers alone. `fresh` reads only the gaps of a new level 1 character in one go (no parts), without S4. `read <id>` reads one reader alone (S4 on a new Forever character, which may crash the game). |
| `/ctp collect crashed`, `/ctp collect full` | 424 | v19: after a crash in a Forever values or shapes part, `crashed` splits the part that ran in two (a part of one function is skipped and named in the report), then `/ctp collect` goes on. `full` runs the harvests again even when their rows are saved. |
| `/ctp tooltip scan` (`<id>`) | 298 | A private `GameTooltipTemplate` tooltip owned by `WorldFrame` with `ANCHOR_NONE`: how many `TextLeftN` and `TextRightN` exist before use, which calls fire `OnTooltipCleared` (`SetOwner`, `SetText`, `AddLine`, `ClearLines`, `Show`, `Hide`, `SetHyperlink`, `SetItemByID`), the right text after a single line, `GetItem`'s answers (also for a link with its own name, read on a cleared tooltip; a refused link is a failed step), and the default text colour. Item 6948 by default. |

## Workflow observations

On Era or Forever, start outside combat with `/ctp evidence on`. Start in the open world for an idle score reading. Continue normal play. No PvP, purchases, achievements or trades are required. `/ctp evidence` reports the number of sample categories, skips and errors. Use `/reload` to save and stop. Starting again while active keeps the same window. Stopping either listener stops both while evidence collection is active. The ordinary `eventtypes` command alone never starts workflow reads.

The first opt-in starts the [passive event listener](#passive-event-types) or shares an existing one. Each build has its own `CTProbeDB.observations[version.build]` record with revision 1, registration outcomes, event counts, skipped and failed callback totals, and samples. One previous window is retained separately. Reload always requires a new opt-in. A silent listener or a missing reading cannot establish absence.

- **Scores.** Record the two team queries and winner at idle. Only on Arathi Basin map 529, watch world entry, leaving combat, score updates and match completion. Pair the first playing and final snapshots with visible widget scores from the same callback where available. A later paired snapshot can replace an unpaired one. The Era parser recognizes the English bases and resources labels. Direct results preserve up to four positions as numbers or fixed tags. The reader never queues or requests a scoreboard refresh.
- **Rewards.** When a quest completion panel opens or an achievement is earned, read its count. Only a positive count permits a first ordinary choice or indexed reward read. Keep the count and ordered result types. A positive example can replace an empty one. This does not measure treasure picker contents.
- **Trade.** Forever records the ordered argument types on opening, closing and both currency notifications. It never reads amounts or accepts a trade.
- **Limits.** Workflow reads skip combat. They run at most eight times per context event or 64 times per score event. Repeated scoreboard updates are limited to one every two seconds. The passive listener still counts signals separately. Neither path stores names, links or chat in its observation records. Keep the full saved file private.

Review with `python3 tools/score_evidence.py --client era /path/to/CTProbe.lua` or substitute `forever`. The report distinguishes an idle zero pair, historical zeroes against a valid display, a conflicting result and missing evidence. It compares known result shapes separately. An observed signature does not verify field meaning or grant coverage. Review the event session as described below.

## Passive event types

Opt in with `/ctp eventtypes on` during normal play. No specific actions are required. Use `/ctp eventtypes` for session totals. `/ctp eventtypes off` stops listening. Use `/reload` to save. This command does not run an inventory, fire events or request a service.

Both clients watch countdown cancellation, soft interaction changes, channel and empower stops, and expansion updates. Era also watches `ACCOUNT_MONEY`, `SUPER_TRACKING_CHANGED` and `HONOR_LEVEL_UPDATE`. Forever also watches `PLAYERBANKBAGSLOTS_CHANGED`. An unavailable event does not prevent other registrations. A quiet session cannot establish that an event never fires.

`CTProbeDB.eventTypes[version.build][event]` holds counts keyed by argument count and ordered Lua types. The listener keeps trailing nils and masks secrets. It saves no argument values, timestamps or player identifiers in this table. It keeps up to 16 distinct signatures per event per build and drops callbacks with more than eight arguments. The status message includes the dropped count. Keep the full saved file private.

`CTProbeDB.eventTypeSessions[version.build]` keeps the latest listening window separately. Starting from off replaces that window. Repeating `on` while listening keeps it. The window has its own signature limit, registration results and drop count. The message shows both counts if the cumulative table rejects a sample the window can save.

The related count tracks activity in the same window. Era counts money, quest watch, PvP kill and rank changes. Forever counts bank tab changes. A related event alone cannot confirm a legacy callback. Compare the saved window with `python3 tools/coverage.py --client era --event-session /path/to/CTProbe.lua` or use `--client forever`. The [maintainer guide](../../docs/maintaining.md) explains the results.

## One recording session (#1086)

`!CTProbeSession` only collects. The CheckThat plan `plans/ctprobe-session.yaml` guides the player: wait for the readings, fight one easy monster, `/reload`, log out. The addon saves the order of events and timers with a time and a frame, edit box text by frame, repeated sounds, font shadow values, execution warnings and two texts anchored to each other. It takes one screenshot of a covered screen. `CTProbeSessionLoD` loads on demand. `CTProbeFileA`, `CTProbeFileB` and `CTProbeFileC` read the [prepared damaged files](damaged/README.md). The answers are in [the contracts](../../docs/contracts.md#one-recorded-session-1086).

Install all five with CheckThat and no other addon. The results are in `CTProbeSessionDB.loads[build]`. Names of other addons, characters and items are not saved. `tools/test_ctprobe_session.py` plays the session in the fake client.

## Measure the fake client's guesses (#298, #286)

One session per client, Era and Forever. Install `CTProbe` and `!CTEarly` (both folders), with CheckThat and no other addon.

1. Log in. Chat shows `measure: v18 automatic readings done` (the number is the CTProbe version) and the `!CTEarly` line. Readings that wait for an action (combat, Shift, chat order, tooltip) are kept once complete, so a relog does not lose them.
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

## One command for everything (v18)

Run one session per client while standing still in a city, out of combat, with only CTProbe loaded. Type `/ctp collect`. It runs measure status, harvests, `/ctp shapes`, `/ctp values`, and `/ctp measure widgets` in bounded parts. After each part it prints `collect: part N of M saved in memory; type /reload, then /ctp collect (K parts left)`: type `/reload`, wait for login, and run `/ctp collect` again. Forever runs at most 10 parts and Era at most 5. The last part prints `collect: done; /reload to save`. If the client crashes, only the active part is lost; `/ctp collect status` shows saved progress. After the final `/reload`, log out and run `ct recordings --src <CTProbe.lua>`, `ct shapes --src <CTProbe.lua>`, and `ct values --src <CTProbe.lua>`. To rebuild the atlas list from Blizzard's UI source, run `python3 tools/ctprobe/gen_atlas_names.py <wow-ui-source folders>`.

The v17 values also read exact returns for `C_GameRules` (every `Enum.GameRule` value), the specialization calls (each class id, spec index and spec group), `C_Map.GetAreaInfo`, `GetMapGroupID`, `GetMapGroupMembersInfo` (ids of the harvested maps), the daily reset beside the server time, `C_ChatInfo.GetChannelShortcutForChannelID` (ids of the default channels only; no channel name is saved), `C_Minimap.GetViewRadius` at each zoom (your zoom is put back) and `SecondsFormatterMixin.Format` for 0, 5, 59, 60, 93, 3600, 3700 and 90000 seconds in each abbreviation mode, with and without a maximum interval.

## Measure return values for level 9

Manual `/ctp gaps read <id>` uses the same client list as automatic collection. On Forever, the existing M4 reader also supplies `ct values` with the two game-rule queries. Each function needs one result of the expected type for every rule ID. Failed, incomplete or conflicting readings cannot fill that function. Existing values on the same build take priority. This adds no calls. Older M4 captures contain only the first result and cannot establish the return count.

CTProbe saves values and shapes only when the whole part finishes. A reload during a part keeps the previous completed data for that build. Wait for the completion message before reloading. This change cannot repair incomplete records from older probes.

One session per client, Era and Forever, with CheckThat and CTProbe only (no `CTProbeGameType`, no `!CTEarly`), standing still in a city, out of combat:

1. `/ctp harvest maps` and `/ctp harvest spells 1 60000` first, so the probe knows the game's own names. Without them it keeps only enum tokens and the global strings.
2. `/ctp values`. Chat ends with `values: N functions recorded; /reload to save`. Then `/reload` and log out.
3. `ct values --src <that CTProbe.lua>`. It writes `tools/clients/measured-values.json` and says how many strings it redacted. Review the diff and open a pull request.

Nothing personal is saved: see the `/ctp values` row above. The values are those of your character and settings; the fake client uses them only for functions no model covers (`docs/contracts.md`, level 9 measured values).

## Harvest game data for level 8 (#373)

Game data that is the same for every player, which the fake client's level 8 answers from. Run on Era and on Forever, with only CTProbe loaded:

1. `/ctp harvest maps`. Chat says how many maps it read. `/ctp harvest items 1 60000` (v15) reads 300 item ids a batch, asks for uncached items and waits for them to load; run it again with the next range when `/ctp harvest status` names a stopped scan.
2. `/ctp harvest spells 1 60000` (Forever reaches higher ids; `/ctp harvest spells 60001 500000` there). It reads 500 ids a frame; `/ctp harvest status` says how far it got.
3. `/reload` and log out, then `ct recordings --src <CTProbe.lua>`. In a checkout it writes `tools/recordings/<client>-maps.json` and `<client>-spells.json`; review the size and open a pull request. An addon author can pass `-o MyAddon/recordings` and name that folder in `offline.recordings` or `ct test --recordings`.

Nothing personal is read: map names, types, parents, instances and world rectangles, and spell names and icons.

## One collection per client (v19, #424)

Every fact the fake client still guesses is a gap in `tools/ctprobe/gaps.json` (id, category, clients, source, session step). `tools/ctprobe/gen_gap_list.py` writes `CTProbe/GapList.lua` from it, and `tools/test_ctprobe_gaps.py` fails when a guessed fact names no gap, when a gap the probe can read has no reader, or when the probe writes a key the importer does not read.

A session plan repeats "reload, then `/ctp collect`" until chat says `collect: done` (`CTProbeDB.collect.stage` is past the last of 15 stages): about 8 to 12 parts on Era and about 22 on Forever, with a reload of 20 to 40 seconds each. The fresh-character plan runs `/ctp gaps fresh` instead (one go, only the C gaps, then `gaps: fresh character readings done; /reload to save`).

The idle stage can play the checkbox sound several times. C8 compares immediate repeats on the default and SFX channels over four seconds. Combat interrupts delayed playback. No listener response is required.

The readers are in `CTProbe/Gaps.lua` (the rules) and `GapsUnit.lua`, `GapsItems.lua`, `GapsUI.lua` and `GapsSystem.lua`. Each writes `CTProbeDB.gaps[build][CLASS-Race-level][id]`: a value, or `{ err = text }` when the call raised. Idle readers run in the `gaps` stage of `/ctp collect`; scene readers record while the player does the session steps (target a creature, open a vendor, the bank, the map). `CTProbeDB.gapsStatus` names each reading (`U6_hostile = true`, `W13_complete = true`), so the plans `plans/collect-session.yaml`, `plans/collect-fresh.yaml`, `plans/collect-checks.yaml`, `plans/collect-v20.yaml` and `plans/collect-v21.yaml` check each step by themselves.

v19 `/ctp collect` skips the harvests already saved, then runs the gap readers, the item fields (bind type, sell price, stack size and more for every harvested item), the shapes and the values. The gap readers run 25 a part on both clients; on Forever the shapes and values read every name, 40 and 60 a part. The game cannot save anything when it crashes, so after a crash type `/ctp collect crashed`: the part that ran is split in two, and a part of one reader or function is skipped and named in `/ctp gaps`.

H10 waits for a file-scope reading from `!CTEarly` on the same build and a callable handler to restore. A matching build alone cannot establish that the reading came from this session.

Companions, each with a `_Vanilla` and a `_Camelot` TOC: `CTProbeGameType` (game types and the other TOC directives, H1 and H2), `CTProbeLoD` (a load-on-demand addon with saved variables, H5), `CTProbeDepA` and `CTProbeDepB` (a dependency's saved variables at the dependent's `ADDON_LOADED`, H3), `CTProbeQuirks` (a TOC file missing from disk, mixed-case XML tags, a path from the addon root, H7) and `!CTEarly` (the error handler at file scope, H10). At login Classic Era reports four load errors: two `textlocale_*.lua` files of `CTProbeGameType` and the missing `MissingFromDisk.lua` and `missing_dir/AlsoMissing.xml` of `CTProbeQuirks`. They are expected. H2 and H7 record which files loaded. Turn them all off before a census.

`CTProbeWidgets` runs by itself after login, in about ten seconds, and needs no other part of CTProbe. It reads edit box, size, range, click, label and anchor behavior on its own frames. Version 2 adds the order of `OnShow` and `OnHide` (#1061) and the place of a scroll child. Wait for its "done" line, then `/reload`. Convert the two saved files into `tests/fixtures/CTProbe/widgets.json`.

`CTProbeSaved` and `CTProbeSavedOdd` (#1060) write made-up values to their own saved variables files and note what comes back after a load. Log in, type `/reload` twice, then copy both files: the text of the file is the evidence. Infinity and not-a-number have a file of their own, because the game may not read that file back.

PRIVACY: a reading keeps numbers, booleans, enum tokens, game paths and game text. It never keeps a character, realm, guild, friend or other player name, chat text, mail, money, a loadout or a name the player typed; GUIDs and cast ids are masked. `tests/test_ctprobe_gaps.lua` runs every reader at offline level 9 on both clients with invented names planted and fails when a saved string holds one, or when a reader calls a function that acts.

W13 resumes by frame name across reloads. Each part keeps prior readings for names still present and reads up to 3,000 remaining frames. The progress count can change when the UI changes. A missing frame list leaves the previous readings intact. During import, a partial scan cannot replace a completed scan for the same character key. Earlier measurements keep their original build.

Readiness counts a bank opening and a breath timer separately. A bank interaction alone or a fatigue timer leaves the corresponding check open. Era also requires the banker interaction. Forever needs both vendor types on one character profile. Chat, target and conversation variants can come from different profiles on the same build. Readiness checks presence. Replay checks behavior.

Use `ct gaps --src <CTProbe.lua> --preview` to check the merged readings without writing files. After the session: `ct gaps --src <CTProbe.lua> --check` prints the same readiness lines from the saved variables; without `--check` it merges the readings into `tools/clients/measured-gaps.json`. The importer drops every private field name (`name`, `realm`, `guild`, `money` and others) except `name` in S3 and U12, where it is game text (talent, spec and skill line names), and unpacks v21 packed strings in C1 (`rows`), C2 (`chunks`) and W13 (`frames`) for validation.

## Stock window readings (#1040 to #1045)

`CTProbeWindows` records the size, place and shown state of stock windows that you open, to compare the fake client with the game. It needs no other part of CTProbe and works on Classic Era and Forever.

1. Copy the `CTProbeWindows` folder into `Interface/AddOns`, enable it and log in. Open nothing while the list says **Wait...** (a few seconds, out of combat).
2. Open each window on the list, out of combat. Leave it open until its row says done. The row shows the default key.
3. Press **Finish** if you cannot open the rest. The extra rows are optional.
4. When the list says to, type `/reload`.
5. Copy `CTProbeWindows.lua` from `WTF/Account/<account>/SavedVariables`.

The list ends with **All required windows are done. Type /reload to save.** (or **Finished, some windows skipped**). A later login on the same game build keeps the result. `/ctwin` shows the list again and `/ctwin reset` starts the windows over.

**What it saves.** `CTProbeWindowsDB` holds the probe version, game build, screen (UIParent) size and scale, and for each window the type, shown and visible state, size, screen rectangle, anchors, strata, level, scale, ID and enabled or checked state of a fixed list of frames. A frame that is missing or forbidden is marked. Five seconds after you enter the world it also saves, as `login`, only whether each frame that its XML hides is shown. As `extra` it saves the height of its own test text and the UI scale at each stage of loading, and when its own invisible tooltip sets the Hearthstone item. **Privacy.** It reads no player text, unit, chat, item, account or server value. It only reads: it never opens, changes or hooks a Blizzard frame, and it waits in combat.

The path lists come from `tools/clients/frame-layout.json` (`python3 tools/ctprobe/gen_windows.py`). The login list also needs the UI sources (`era=<dir> forever=<dir>`, or `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER`). Without them, the list in the file is kept and `--check` skips it. To compare:

```sh
CT_PROBE_DUMP=1 luajit tests/test_level9_window_probe.lua > dump.txt
python3 tools/window_probe_compare.py CTProbeWindows.lua dump.txt
```

## Versions

- **v2:** measured the combat state driver, anchoring protected frames, and taint from a replaced global (#98).
- **v3:** added lifecycle order, tooltip hooks, `hooksecurefunc` taint, script time, and fixtures.
- **v4:** added armed window capture.
- **v5:** recorded two of each window (gear vendor, class trainer), money and item info beside them, and auction links (#240).
- **v7:** kept the last update per opening, skipped trainer headers, recorded trainer kind and filter, waited for complete auction rows, cleared old rows on arm, and added `/ctp record status`.
- **v8:** kept table returns three levels deep, stored table arguments, and recorded Forever's auction house (`browse`, `itemsearch`, `commodity`) (#234).
- **v9:** added `/ctp record <call>` (#214).
- **v10:** added `/ctp measure`, `/ctp item`, `/ctp tooltip scan`, automatic level 7 readings (#298), and `!CTEarly` (#286).
- **v11:** kept completed combat, Shift, chat order, and tooltip readings across relogs.
- **v12:** recorded unregistered `CHAT_MSG_` events as `false` in `measure.chat.registered` instead of `"error"`.
- **v13:** added `/ctp harvest maps` and `/ctp harvest spells <first> <last>` (#373).
- **v14:** added `measure.addons.checkThat`, `measure.chatFrame` (#393), `measure.timers` (#388), `measure.debugstack` (#389), `measure.virtualFont` (#390), and `measure.gameTypes` (#406).
- **v15:** added `/ctp shapes` and `/ctp harvest items <first> <last>`.
- **v16:** added `/ctp values`.
- **v17:** added `/ctp collect`, `/ctp harvest atlases|traits|itemclasses|spellflags`, `/ctp measure widgets`, extended item fields, and exact return values.
- **v18:** partitioned `/ctp collect` into bounded batches with `/reload` prompts, packed harvested rows into JSON strings, and paced Forever item requests.
- **v19:** added the gap readers (25 a part; H4 and S4 alone; the readers that call Blizzard menus, popups or panels in the last part; V1, V2 and M14 after the values), `/ctp gaps fresh` and `/ctp gaps read <id>`, `/ctp gaps`, `CTProbeDB.gaps` and `gapsStatus`, the item fields stage, Forever shapes and all values in crash-tolerant parts (`/ctp collect crashed`), skipped saved harvests (`/ctp collect full`), and the companions `CTProbeLoD`, `CTProbeDepA`, `CTProbeDepB` and `CTProbeQuirks` (#424).
- **v20:** U6 reads a red creature as hostile, a yellow attackable one as neutralAttackable and an attackable friendly unit as attackableFriendly, and moves a v19 yellow "hostile" reading to neutralAttackable at login; I10 starts a pick-up only on an item lock or a cursor that leaves the default; I17 reads the Encounter Timeline half a second after Edit Mode opens and keeps the closed reading. Session: `plans/collect-v20.yaml` (#425).
- **v21:** C1 saves every `ConsoleGetAllCommands` row (packed in `rows`); C2 saves every full macro icon picker list (packed in `chunks` of 200); W13 reads every named frame in resumable 3,000-frame parts over `/reload` (`frameparents` stage, `W13_complete` status flag); I10 keeps a pick-up burst open while an item is held and records `putdownSame` and `putdownEmpty` variants. Session: `plans/collect-v21.yaml` (#468).


## Quick widget results

The first complete sample on each build stays in `CTProbeDB.quickWidgets[build]`.
On failure the probe hides the temporary widgets and leaves the build available
for retry. The probe stores only numeric readings. It uses its own text and
does not read player input. This short sequence omits layout changes and the
full method sweep. It cannot replace W23 or establish the cause of a historical
difference by itself.

From the CheckThat checkout, run
`python3 tools/preview_calibration.py /path/to/CTProbe.lua quick`.
The comparison reads the newest quick sample for one client. It shows both
builds and lists differences in cursor readings in setter order. It writes
no fixtures. A difference across builds needs review before changing the model.
