# CheckThat — Offline test changelog

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

This page shows how offline testing evolves: `ct test`, `ct offline`, the fake client, and the tools and game recordings behind them. The [addon changelog](../CHANGELOG.md) lists what players see in the game.

Each section is one commit on `main`, newest first. Commits that change nothing for offline testing are left out. A pull request adds its own section at the top, without a commit link. The next one fills in that link.

A level sets how closely the fake client follows the game. An entry marked "Changed" or "Fixed" can change the result of a test. See [Offline levels, shared server, and secret values](offline-levels.md) for how each level works, and [Test your addon's Lua](addon-tests.md) for how to write tests.

## 2027-01-01 · [#PRNUM](https://github.com/NullStatBonus/wow-checkthat/pull/PRNUM)

- Fixed: **`ctx.secretAnswers` on Classic Era.** At level 11, it now returns `false` on Era without the option `secrets`. Before, the same test passed on Forever and raised on Era. `secrets = false` and levels 9 and 10 still raise.
- Fixed: **`clientState` refuses each `incoming*` area.** Before, it refused three of the 11 and did nothing with the others. A test that passes one of the others now stops and names the area. Use `ctx.state` in the test.
- Fixed: **A plan warning for long `op: missing` checks.** A plan with a `purpose` now gets the absence warning for an `auto` step that checks a missing fact, has a `timeout` above 60 seconds and has no `notes`. Before, only `absent: true` gave it. `ct check`, `ct check-plan` and `ct verify-addon` stop at a warning: shorten the timeout or explain it in `notes`.
- Fixed: **The level in the "UI code is not set up" message.** It now names the level of the test or plan. Before, it always said level 10.

## 2027-01-01 · [#1316](https://github.com/NullStatBonus/wow-checkthat/pull/1316)

- Fixed: **The cache of `ct test` no longer grows with each copy of an addon.** Copies in different folders now share their entries, and messages still name the file of each copy. Before, a project that copies its addon to a new folder for each run added a full set each time and never used it again. `ct test` now also removes the oldest entries above 1 GB from the default folder.

## 2027-01-01 · [#1314](https://github.com/NullStatBonus/wow-checkthat/pull/1314)

- Fixed: **Backdrops in the browser preview.** `ct test --render` now draws the background and border of a `BackdropTemplate` frame. Before, the pieces had no position at level 9, `WHITE8X8` was a striped placeholder, and the top and bottom borders were missing. A frame with only a `bgFile` no longer shows a white border.
- Fixed: **Image colors in the browser preview.** `SetVertexColor` now colors an image and a `SetColorTexture` texture. Before, both kept their own color. The last of `SetTexture`, `SetAtlas`, and `SetColorTexture` decides what shows, and a status bar can take the name of an atlas.
- Fixed: **Backdrop piece positions at level 9.** `GetLeft`, `GetWidth`, and similar calls on a backdrop piece now give its place, as at levels 10 and 11.
- Fixed: **No stock message in front of the preview.** At levels 10 and 11, "Couldn't load Blizzard_GroupFinder_VanillaStyle: Missing" covered the middle of each scene. From level 9, `C_AddOns.LoadAddOn` now loads this addon, as the game does at login.
- Fixed: **Fonts of button labels at levels 10 and 11.** A `<ButtonText>` label now takes the `<NormalFont>` of its button. Before, the label of a stock tab had size 12 and not 10, and Classic Era tabs were too narrow.
- Fixed: **The same scene in each run.** A frame pool now gives its frames back in a fixed order. Before, `--replay-input` could stop on WoW Forever with "Recording scene or target changed".
- Fixed: **Stable `painted` checks.** A browser redraw that changes a color by one level no longer gives "Browser paint did not settle".

## 2026-12-31 · [#1290](https://github.com/NullStatBonus/wow-checkthat/pull/1290)

- Changed: **Faster test start on macOS and Linux.** At level 9 and up, `ct test` prepares one client for each game version. It runs each test in its own copy, with files and tests in parallel, while `-j 1` runs one client after the other. Seven test suites of six addons took about 6 minutes together and not 22 (level 11, both clients). The order and content of the report stay the same, and `C_AddOns.LoadAddOn` keeps loaded addons in the addon list. `CT_ZYGOTE=0` uses the older sharing mode, and `CT_FORK=0` loads the addon for each test. See [Fast test start and cache](addon-tests.md#fast-test-start-and-cache).
- New: **Cache for prepared client data and compiled addon files.** `ct test` stores reusable data in `~/.cache/checkthat/bin-v1` (or under `XDG_CACHE_HOME`; `%LOCALAPPDATA%\checkthat\bin-v1` on Windows). Each entry checks its source files, so an edited file never reads an old entry. `ct test` removes entries older than 14 days from the default folder, and `CT_CACHE=0` turns the cache off.
- Changed: **Safe ordering for shared file state and external calls.** A test that leaves state behind runs with the rest of the file in order in one process. Files with state that cannot be compared or with file-scope `math.randomseed` also run in order in one process with the prepared client. Files that open files, start processes, or use `ffi`, `package.loaded`, the registry, or `debug.upvalue` functions (or a helper that does) do not run in the prepared client; `ct test` loads each once and runs its tests in order in one process with a new load of the addon for each test, as with `CT_ZYGOTE=0`. `--timing` names the reason for files that start in order for those rules. If a test file makes other tests when it loads again, the file fails with a message that says so.
- Changed: **Crashes, timeouts, and a hung runner.** With the prepared client, a test that crashes or passes the 300-second limit (`CT_TEST_TIMEOUT`) keeps its failure and does not run again, also when an earlier test of the file changed state, and the other tests of the file still run. In a file that runs outside the prepared client (such as one that opens files, starts processes, or uses `ffi`), the other tests of that file do not run after a crash or timeout. If the runner itself hangs, `ct test` stops it when no test started or ended for the time limit plus 60 seconds; the message names `CT_ZYGOTE=0`.
- Changed: **The script limit of `ct test` counts instructions only.** At level 9 and up, the 100-million limit counts only Lua instructions of the addon and Blizzard UI code it calls. Before, each call counted 20 units. A script with very many calls can pass where it stopped before. A script that never ends still stops.

## 2026-12-30 · [#1288](https://github.com/NullStatBonus/wow-checkthat/pull/1288)

- Changed: **The 300-second limit is for one test.** Before, all tests of a file on one client had 300 seconds together, so a long file could fail on a slow computer. The message now names the test that did not end.
- Changed: **Tests with the same options share one load of the addon.** This is on again on macOS and Linux. Results that a later test can change are not shared, and a file with state that cannot be compared does not share. Seven addon suites gave the same reports with and without it. `CT_FORK=0` turns it off.
- Changed: **Each test starts with the same random numbers.** Before, they depended on the tests before it.
- Changed: **Faster start and faster frames.** The fake client starts about 10% faster. A test with 4,600 frame steps took 35 seconds and not 64 on Forever (level 11).
- Changed: **The script budget counts later.** The default limit of 100 million units counts every call only after the first 2 million instructions of a script. A script very near the limit can now pass.

## 2026-12-30 · [#1284](https://github.com/NullStatBonus/wow-checkthat/pull/1284)

- Changed: **Faster start of each test file at level 9 and up.** Blizzard's XML files are parsed once for each test file and not up to five times. A small test file took 10.5 seconds and not 11.2 on Forever, and 5.5 and not 5.7 on Classic Era (level 11).

## 2026-12-30 · [#1283](https://github.com/NullStatBonus/wow-checkthat/pull/1283)

- Changed: **Reloads and long test files are faster.** A test file with 31 settings tests took 206 seconds and not 259 on Forever, and 109 and not 131 on Classic Era (level 11).
- Fixed: **Memory after `ctx.reload`.** The fake client before the reload stayed in memory until the end of the test. Each one held 120 to 220 MB.

## 2026-12-30 · [#1282](https://github.com/NullStatBonus/wow-checkthat/pull/1282)

- Fixed: **Ctrl+C in a parallel run.** `ct test` now waits for the running jobs before it removes its temporary folder. Before, it could end with "Directory not empty".

## 2026-12-30 · [#1268](https://github.com/NullStatBonus/wow-checkthat/pull/1268)

- Fixed: **`--timing` counts a shared result when the report uses it.** Before, it also counted results that were thrown away after another test changed the state. The line now names those apart.
- Fixed: **More tests share with `CT_FORK=1`.** A test with other options no longer ends the sharing when it changes nothing.
- Fixed: **Time of a live preview.** `--timing` with `--live` or `--replay-input` showed 0 seconds.

## 2026-12-30 · [#1269](https://github.com/NullStatBonus/wow-checkthat/pull/1269)

- Changed: **Long test files start first.** `ct test` starts the files with the most tests first when it runs files in parallel, so that a long file does not run alone at the end. The report keeps its order.

## 2026-12-30 · [#1267](https://github.com/NullStatBonus/wow-checkthat/pull/1267)

- Fixed: **A crash stays a failure with `CT_FORK=1`.** When a test with other options changed state in between, the crashed test ran again and could pass. It now keeps its failure and does not run again.

## 2026-12-30 · [#1262](https://github.com/NullStatBonus/wow-checkthat/pull/1262)

- New: **See where the time goes.** `ct test --timing` prints the time, client loads, reloads and frame steps of each test file. With `CT_FORK=1` it also counts the shared results that were used or discarded.
- Fixed: **One attempt less.** With `CT_FORK=1`, a test that leaves state behind was tried twice in a copy before its normal run. It is now tried once.

## 2026-12-30 · [#1261](https://github.com/NullStatBonus/wow-checkthat/pull/1261)

- Changed: **`ct test` loads the addon for each test again.** Since 1.9.0, shared loads were thrown away and done twice. CheckThat's own 24 tests now take 107 seconds instead of about 130. `CT_FORK=1` turns sharing on. It is faster for some addons, but it can miss state that one test leaves for the next.

## 2026-12-30 · [#1260](https://github.com/NullStatBonus/wow-checkthat/pull/1260)

- Fixed: **A test that crashes its process fails.** On macOS and Linux, `ct test` could run such a test again and report a pass. It now names the signal or the exit code and does not run the test again.

## 2026-12-28 · [`3b9e1dbd`](https://github.com/NullStatBonus/wow-checkthat/commit/3b9e1dbd) · [#1247](https://github.com/NullStatBonus/wow-checkthat/pull/1247)

- Fixed: **The range of a scroll frame.** At level 10 and up, frames at every depth of the scroll child count. A scroll frame without a place has no range. Before, 596 of 3,000 random cases differed from the game.
- Fixed: **Text and number functions.** At level 10 and up, `strcmputf8i`, `strupper`, `BreakUpLargeNumbers`, the `bit` functions and `%x` answer as in the game. Before, 213 of 3,000 random cases differed on Classic Era and 181 on Forever.
- Fixed: **Sliders.** At level 10 and up, a new range does not run `OnValueChanged` when the value moves only by rounding.

## 2026-12-28 · [`c7d1c2a3`](https://github.com/NullStatBonus/wow-checkthat/commit/c7d1c2a3) · [#1246](https://github.com/NullStatBonus/wow-checkthat/pull/1246)

- Fixed: **Sliders and status bars.** At level 10 and up, a slider keeps its value on a step, also without `SetObeyStepOnDrag`. The first value after a range always runs `OnValueChanged`. A range alone does not run it while no value is set. `valueStep` and `defaultValue` in XML count. Before, 1,379 of 3,000 random cases differed from the game.
- Fixed: **The range of a scroll frame.** At level 10 and up, it covers the frames in the scroll child, as in the game. Before, only the size of the child counted.
- Fixed: **The order of `GetPoint`.** At level 10 and up, the points come row by row from the top left. Before, they came in the order of the `SetPoint` calls.
- New: **More random cases for the game.** `plans/sample.yaml` also compares scroll frames, points, show and hide, values, hooks and text functions. It measures letters for a later text model.

## 2026-12-28 · [`282b5a1a`](https://github.com/NullStatBonus/wow-checkthat/commit/282b5a1a) · [#1245](https://github.com/NullStatBonus/wow-checkthat/pull/1245)

- Fixed: **Places and sizes of frames.** At level 10 and up, a plain frame or an empty texture without a width or a height has no place, as in the game. Crossed sides give the size 0. Before, 2,428 of 3,000 random layouts differed from the game. After the fix, 3,000 new ones were all equal on both clients.

## 2026-12-28 · [`cf425873`](https://github.com/NullStatBonus/wow-checkthat/commit/cf425873) · [#1244](https://github.com/NullStatBonus/wow-checkthat/pull/1244)

- Changed: **`ct test` runs level 11 by default.** The server replies later, as in the game. An addon that reads money or bags right after a request fails. `CT_TEST_LEVEL=10` gives the old default.
- Changed: **Assumed answers that only Blizzard's windows read.** The report names them, and the score stays at level 11. Before, they lowered the score to PARTIAL without a fault in the addon.

## 2026-12-28 · [`e9712ab9`](https://github.com/NullStatBonus/wow-checkthat/commit/e9712ab9) · [#1242](https://github.com/NullStatBonus/wow-checkthat/pull/1242)

- New: **Random layouts compared with the game.** A new plan compares 3,000 random places and sizes in one step. A run without a difference shows that at most 0.1% of such layouts differ, with 95% confidence.

## 2026-12-28 · [`019d6a50`](https://github.com/NullStatBonus/wow-checkthat/commit/019d6a50) · [#1238](https://github.com/NullStatBonus/wow-checkthat/pull/1238)

- New: **Compare Classic Era with the simulator.** `plans/compare-era.yaml` compares 114 answers of the game with the simulator. Before, only Forever had such a plan.
- Fixed: **Loading an item on Classic Era.** At level 10 and up with Blizzard's code, `Item:ContinueOnItemLoad` works for every recorded item. Before, it failed for items that the test did not add.
- Fixed: **Four answers on Classic Era.** At level 10 and up, `UnitName` of an unknown word, `GetItem` of an empty tooltip, lines after `SetWordWrap(false)` and a repeated `ContinueOnItemLoad` answer as in the game.

## 2026-12-28 · [`0d372419`](https://github.com/NullStatBonus/wow-checkthat/commit/0d372419) · [#1237](https://github.com/NullStatBonus/wow-checkthat/pull/1237)

- Fixed: **Line count of a text that no longer wraps.** On Forever at level 10 and up, `GetNumLines` keeps its count after `SetWordWrap(false)`, as in the game. Before, it answered 1.
- Changed: **`checkThat = "installed"` without CheckThat.** The error also names the level and the options that keep CheckThat from loading.

## 2026-12-28 · [`4ccb501d`](https://github.com/NullStatBonus/wow-checkthat/commit/4ccb501d) · [#1235](https://github.com/NullStatBonus/wow-checkthat/pull/1235)

- New: **The real CheckThat next to your addon.** `checkThat = "installed"` loads the whole addon from the folder beside yours, with its commands, windows and saved variables. Before, a test of several addons could only use a stand-in.

## 2026-12-28 · [`24abbf96`](https://github.com/NullStatBonus/wow-checkthat/commit/24abbf96) · [#1233](https://github.com/NullStatBonus/wow-checkthat/pull/1233)

- Fixed: **Protected frames in combat.** At level 10 and up, Blizzard's own code can change them, as in the game. Before, a test that entered combat could get a warning and LOW confidence without a fault in the addon. A call that the addon makes or causes stays refused.

## 2026-12-28 · [`4f2ba5cc`](https://github.com/NullStatBonus/wow-checkthat/commit/4f2ba5cc) · [#1232](https://github.com/NullStatBonus/wow-checkthat/pull/1232)

- New: **Assumed answers of the login.** At level 11 the report names the assumed answers that Blizzard's windows take during the login. They do not lower the score.

## 2026-12-28 · [`b23b0422`](https://github.com/NullStatBonus/wow-checkthat/commit/b23b0422) · [#1231](https://github.com/NullStatBonus/wow-checkthat/pull/1231)

- Fixed: **Absent units.** At level 10 and up, `UnitPowerType`, `GetUnitPowerBarInfo` and `UnitThreatSituation` answer an absent unit as the game does. Before, the report listed them as defaults.
- Fixed: **Methods without a return value.** At level 11 a call from Blizzard's windows, such as `Minimap:UpdateBlips`, does not lower the confidence.

## 2026-12-28 · [`5d56013b`](https://github.com/NullStatBonus/wow-checkthat/commit/5d56013b) · [#1230](https://github.com/NullStatBonus/wow-checkthat/pull/1230)

- Changed: **Answers that no recording holds.** At level 11 the report names a game rule, an area or a cooldown viewer entry that was never read in the game. Before, the test could score HIGH on such a value.
- Fixed: **`GetGameRuleAsFloat` with decimal places.** At level 11 it uses the recorded value of the rule. Before, it answered 0.

## 2026-12-28 · [`e99a71b0`](https://github.com/NullStatBonus/wow-checkthat/commit/e99a71b0) · [#1229](https://github.com/NullStatBonus/wow-checkthat/pull/1229)

- Fixed: **Highlights in pictures.** `ct test --render` draws the `HIGHLIGHT` layer only while the mouse is over the frame or its highlight is locked. Before, buttons and boxes could look too pale.

## 2026-12-28 · [`7cada180`](https://github.com/NullStatBonus/wow-checkthat/commit/7cada180) · [#1228](https://github.com/NullStatBonus/wow-checkthat/pull/1228)

- Fixed: **Cast time and range of spells.** `GetSpellInfo` answers them at level 10 and up, from published game tables. Before, both were 0.
- Changed: **Casts take the published cast time.** At level 10 and up, this applies to a spell without `castTime` in the test. Before, such a cast was instant.
- Fixed: **Range checks agree.** `ActionHasRange`, `SpellHasRange` and the spell book now give the same answer for one spell.

## 2026-12-28 · [`093c5fb5`](https://github.com/NullStatBonus/wow-checkthat/commit/093c5fb5) · [#1227](https://github.com/NullStatBonus/wow-checkthat/pull/1227)

Level 11 finds an addon that breaks on hidden units in a dungeon. An addon error seen in the game led to this.

- New: **Hidden units on WoW Forever.** In a dungeon or raid, `UnitGUID` and `UnitName` give an addon a secret value for units outside the group. This counts at level 11.
- Changed: **Checks of secret values.** They are on at level 11 for WoW Forever. Before, a test had to set `secrets = true`.
- Fixed: **A test that replaces `type`.** Such a test runs. Before, it ended in a stack overflow.

## 2026-12-27 · [`dafbdb1b`](https://github.com/NullStatBonus/wow-checkthat/commit/dafbdb1b) · [#1224](https://github.com/NullStatBonus/wow-checkthat/pull/1224)

More answers from the first comparison with WoW Forever. These changes count at level 10 and up.

- Fixed: **Font colors.** `GetTextColor` answers the color of the stock font. Before, every font was white. All 441 fonts that WoW Forever answered agree.
- Fixed: **Frames at the edge of the screen.** `SetClampedToScreen` keeps the frame inside. Before, the frame's place ignored it.
- Fixed: **Unknown templates.** `CreateFrame` raises the error of the game. Before, it only gave a warning. A template of a Blizzard addon that loads on demand still only warns.
- Fixed: **Colors and clamping in XML.** A `<Color>`, the `<NormalFont>` of a button and `clampedToScreen` in an XML file count.

## 2026-12-27 · [`cdaf865b`](https://github.com/NullStatBonus/wow-checkthat/commit/cdaf865b) · [#1223](https://github.com/NullStatBonus/wow-checkthat/pull/1223)

The shared server now follows Classic Era recordings in eight more situations.

- New: **Event orders on Classic Era.** An instant cast, a purchase, a repair, training, accepting a quest, a kill, a release and a corpse follow a recording.
- New: **More orders to choose.** Era has two orders of a purchase, three of loot and three of a turn-in. `ctx.server.plan` picks one.
- Changed: **Purchases on Era.** The money and the item come 0.4 seconds after the loot message. Before, all came at once.
- Changed: **Kills on Era.** The experience comes 0.1 seconds after its message. Before, both came at once.
- Fixed: **Release and corpse on Era.** `PLAYER_FLAGS_CHANGED` fires. Before, it fired on WoW Forever only.

## 2026-12-27 · [`47ab0a56`](https://github.com/NullStatBonus/wow-checkthat/commit/47ab0a56) · [#1222](https://github.com/NullStatBonus/wow-checkthat/pull/1222)

- New: **Classic Era recordings.** Two more play sessions add 63 events and 111 player actions. A new character now has every situation on the list.

## 2026-12-27 · [`9373b883`](https://github.com/NullStatBonus/wow-checkthat/commit/9373b883) · [#1221](https://github.com/NullStatBonus/wow-checkthat/pull/1221)

The first comparison with WoW Forever: 107 of 118 answers were equal. These changes count at level 10 and up.

- Changed: **Comparison plan.** Version 2 expects the corrected answers. Three checks no longer depend on the moment they run.
- Fixed: **Frames without a size.** `GetLeft` and its siblings answer nothing for them. Before, they answered a place.
- Fixed: **Sliders.** With `SetObeyStepOnDrag`, a set value moves to the nearest step. Before, it stayed between two steps.
- Fixed: **Numbers in texts.** `GetNumber` reads "12abc" as 12, and `GetText` always answers a text. Before, they answered 0 and a number.
- Fixed: **Tickers.** `IsCancelled` answers false for a ticker that ran out. Before, it answered true.
- Fixed: **Animations.** A group stopped in its first frame runs only `OnStop`. Before, `OnFinished` ran too.
- Fixed: **Item callbacks on Forever.** `ContinueOnItemLoad` inside a callback of the same item runs at once. Before, it ran later.
- Fixed: **Empty answers on Forever.** `UnitName` without a unit answers two nils. `GetItem` of an empty tooltip answers no value.

## 2026-12-27 · [`e44220dc`](https://github.com/NullStatBonus/wow-checkthat/commit/e44220dc) · [#1219](https://github.com/NullStatBonus/wow-checkthat/pull/1219)

- New: **Comparison with the game.** 118 answers of the simulator are written down before a play session. One automatic plan compares them with WoW Forever.
- Fixed: **Scroll range.** At level 10 and up, a scroll frame that gets its size from two anchors has the right range. Before, the range was too large. A scroll child that anchors size counts too.
- Fixed: **Disabled buttons.** At level 10 and up, `GetButtonState` answers `DISABLED`. Before, it answered `NORMAL`.
- Fixed: **Event registration.** At level 10 and up, `RegisterEvent` and `RegisterUnitEvent` answer true, or false for an event the frame already has. Before, they answered nothing.
- Fixed: **Item types.** At level 10 and up, `GetItemInfoInstant` names the type of items whose recording hides it. Before, it answered a row of `x`.

## 2026-12-27 · [`7540049c`](https://github.com/NullStatBonus/wow-checkthat/commit/7540049c) · [#1214](https://github.com/NullStatBonus/wow-checkthat/pull/1214)

- New: **Item descriptions.** `GetItemInfo` answers the description from the published item table of the same build.
- Fixed: **Forever item data.** Prices, stack sizes and other fields work again for 15,862 items. Before, tests that read them stopped at PARTIAL.
- Fixed: **Blizzard's Forever auction window.** Opening it no longer lowers the score because of the WoW Token.

## 2026-12-27 · [`42bb0b6a`](https://github.com/NullStatBonus/wow-checkthat/commit/42bb0b6a) · [#1213](https://github.com/NullStatBonus/wow-checkthat/pull/1213)

- New: **State before the addon loads.** The test option `clientState` sets areas of `ctx.state`, such as game rules, before the login. A declared value replaces an old recording.

## 2026-12-27 · [`8922ef26`](https://github.com/NullStatBonus/wow-checkthat/commit/8922ef26) · [#1209](https://github.com/NullStatBonus/wow-checkthat/pull/1209)

- Changed: **Queries of Blizzard's auction window.** At level 11 they no longer lower the score when your addon and your test use no auction data. The report still names them.

## 2026-12-27 · [`a1a0c41a`](https://github.com/NullStatBonus/wow-checkthat/commit/a1a0c41a) · [#1206](https://github.com/NullStatBonus/wow-checkthat/pull/1206)

- Changed: **When `expectedAbsent` decides.** A global must be absent until the required check passes. The addon or the test can make it after that.
- Fixed: **Tab numbers in `expectedAbsent`.** `AuctionHouseFrameTab1` to `3` count as absent on Forever. The tabs of that window have names and no numbers.

## 2026-12-27 · [`01f541ef`](https://github.com/NullStatBonus/wow-checkthat/commit/01f541ef) · [#1204](https://github.com/NullStatBonus/wow-checkthat/pull/1204)

- Fixed: **Speed of one small test file.** Since #1194, a repository test file with few tests took up to twice as long on its own. It is as fast as before again.

## 2026-12-27 · [`11debaa2`](https://github.com/NullStatBonus/wow-checkthat/commit/11debaa2) · [#1203](https://github.com/NullStatBonus/wow-checkthat/pull/1203)

- New: **Optional addons in `expectedAbsent`.** A claim can name the addon folder and a Lua file that sets the global. Use it for a global with another name.
- Changed: **Names that a client never has.** `expectedAbsent` accepts functions that moved into a `C_` namespace. It also accepts windows of the other client and tab numbers that a window does not have.

## 2026-12-27 · [`a7c354a5`](https://github.com/NullStatBonus/wow-checkthat/commit/a7c354a5) · [#1197](https://github.com/NullStatBonus/wow-checkthat/pull/1197)

- Changed: **Speed with Blizzard's code.** A group of tests that share data no longer runs each test twice.
- Fixed: **Frames on Forever at level 10.** Each bag event made about 20 new frames that stayed, so long tests got slower. The frames are now used again.

## 2026-12-27 · [`94118f0c`](https://github.com/NullStatBonus/wow-checkthat/commit/94118f0c) · [#1194](https://github.com/NullStatBonus/wow-checkthat/pull/1194)

- Changed: **Speed of the test suite.** The repository's Lua tests start from clients that are already built. One group of 23 files uses 40 seconds of processor time instead of 58.

## 2026-12-27 · [`bbfb9bab`](https://github.com/NullStatBonus/wow-checkthat/commit/bbfb9bab) · [#1193](https://github.com/NullStatBonus/wow-checkthat/pull/1193)

- Changed: **Long waits.** `ctx.advance(3600)` runs several times faster. The clock looks only at frames that have had an `OnUpdate` script.

## 2026-12-27 · [`af318de1`](https://github.com/NullStatBonus/wow-checkthat/commit/af318de1) · [#1192](https://github.com/NullStatBonus/wow-checkthat/pull/1192)

- Changed: **Mail attachments with the shared server.** An attached stack stays in its bag slot, locked, until the server takes it. Before, it left the bag at once.

## 2026-12-27 · [`3ba7c955`](https://github.com/NullStatBonus/wow-checkthat/commit/3ba7c955) · [#1191](https://github.com/NullStatBonus/wow-checkthat/pull/1191)

- New: **Time limit.** `CT_TEST_TIMEOUT` sets how many seconds a test file can run. The default stays 300.
- Changed: **Taint at level 10.** `ctx.assertClean()` no longer fails for a global that Blizzard's own code writes. It still fails when your addon or test called that code.
- Changed: **Blizzard's numbers and texts at level 10.** An addon reads the value that Blizzard's code wrote last. Before, it read an old one.
- Changed: **Chat and tooltips at level 10.** `ctx.said()` hears the chat windows that the login built. On Forever, an addon's tooltip callbacks run again.

## 2026-12-27 · [`64b32c86`](https://github.com/NullStatBonus/wow-checkthat/commit/64b32c86) · [#1187](https://github.com/NullStatBonus/wow-checkthat/pull/1187)

- New: **Level 11, only when you ask for it.** It is level 10 with a server that replies later. A test fails when the addon reads money or bags right after a request.

## 2026-12-27 · [`9a64a2a4`](https://github.com/NullStatBonus/wow-checkthat/commit/9a64a2a4) · [#1185](https://github.com/NullStatBonus/wow-checkthat/pull/1185)

- New: **Game windows at level 10.** Each window that two or more addon families use opens and closes on both clients.
- Fixed: **Forever windows at level 10.** The bank window opens, and events reach the windows that use the game's event routing.

## 2026-12-27 · [`90d26781`](https://github.com/NullStatBonus/wow-checkthat/commit/90d26781) · [#1183](https://github.com/NullStatBonus/wow-checkthat/pull/1183)

- New: **Group finder, battlegrounds, duels and summons.** The shared server answers the group finder, battlegrounds, duels and summons.

## 2026-12-27 · [`55fac526`](https://github.com/NullStatBonus/wow-checkthat/commit/55fac526) · [#1182](https://github.com/NullStatBonus/wow-checkthat/pull/1182)

- New: **Chat, channels and addon messages.** The shared server answers chat, channels and addon messages.

## 2026-12-27 · [`39c9428f`](https://github.com/NullStatBonus/wow-checkthat/commit/39c9428f) · [#1181](https://github.com/NullStatBonus/wow-checkthat/pull/1181)

- New: **Groups and guilds.** The shared server answers group and guild requests.

## 2026-12-26 · [`ae528bab`](https://github.com/NullStatBonus/wow-checkthat/commit/ae528bab) · [#1180](https://github.com/NullStatBonus/wow-checkthat/pull/1180)

- New: **Trades.** The shared server answers trades.

## 2026-12-26 · [`04ebf845`](https://github.com/NullStatBonus/wow-checkthat/commit/04ebf845) · [#1177](https://github.com/NullStatBonus/wow-checkthat/pull/1177)

- New: **Secret values.** With `secrets = true`, a test fails when the addon makes a decision on a secret value.

## 2026-12-26 · [`3686b89a`](https://github.com/NullStatBonus/wow-checkthat/commit/3686b89a) · [#1174](https://github.com/NullStatBonus/wow-checkthat/pull/1174)

- New: **Auction house.** The shared server answers auction house requests.

## 2026-12-26 · [`6abb30c7`](https://github.com/NullStatBonus/wow-checkthat/commit/6abb30c7) · [#1173](https://github.com/NullStatBonus/wow-checkthat/pull/1173)

- Changed: **Tooltip lines.** A frame with a field named `lines` is no longer taken for a tooltip.
- Fixed: **Browser preview.** Text anchored to a label no longer overlaps it. A chain of more than 25 anchors now gets its place.

## 2026-12-26 · [`64765452`](https://github.com/NullStatBonus/wow-checkthat/commit/64765452) · [#1171](https://github.com/NullStatBonus/wow-checkthat/pull/1171)

- New: **Combat.** The shared server answers casts, kills, death and revival.

## 2026-12-26 · [`429ee02e`](https://github.com/NullStatBonus/wow-checkthat/commit/429ee02e) · [#1169](https://github.com/NullStatBonus/wow-checkthat/pull/1169)

- New: **Recorded event orders.** With the shared server, events can come in an order that a recording showed. `ctx.server.orders(kind)` lists the orders and their sources.

## 2026-12-26 · [`bf028b57`](https://github.com/NullStatBonus/wow-checkthat/commit/bf028b57) · [#1167](https://github.com/NullStatBonus/wow-checkthat/pull/1167)

- Changed: **Measured answers.** Several answers now match recordings from the game, such as `GetTalentLink` on Era. A reload also closes the vendor, mail and trainer windows.

## 2026-12-26 · [`2bd40e6d`](https://github.com/NullStatBonus/wow-checkthat/commit/2bd40e6d) · [#1166](https://github.com/NullStatBonus/wow-checkthat/pull/1166)

- New: **First journal recordings.** The journal of game events holds sessions from Classic Era and Forever.
- Changed: **Journal on Classic Era.** The probe only listens on Classic Era. It makes no reads of its own there.

## 2026-12-25 · [`e57f79a1`](https://github.com/NullStatBonus/wow-checkthat/commit/e57f79a1) · [#1163](https://github.com/NullStatBonus/wow-checkthat/pull/1163)

- New: **Journal.** CTJournal records events and safe readings during normal play. Its reports list the evidence that is still missing.

## 2026-12-25 · [`cad497c0`](https://github.com/NullStatBonus/wow-checkthat/commit/cad497c0) · [#1162](https://github.com/NullStatBonus/wow-checkthat/pull/1162)

- New: **One-player requests.** The shared server answers every request that needs only one player.

## 2026-12-25 · [`dc4e4122`](https://github.com/NullStatBonus/wow-checkthat/commit/dc4e4122) · [#1161](https://github.com/NullStatBonus/wow-checkthat/pull/1161)

- New: **Shared server.** The `server` option and `ctx.server` make a reply late, lost, refused or out of order. It starts with vendor purchases.

## 2026-12-25 · [`25488551`](https://github.com/NullStatBonus/wow-checkthat/commit/25488551) · [#1159](https://github.com/NullStatBonus/wow-checkthat/pull/1159)

- Fixed: **Speed.** Level 10 logs in faster. An open world map also takes less time.

## 2026-12-25 · [`300004cc`](https://github.com/NullStatBonus/wow-checkthat/commit/300004cc) · [#1158](https://github.com/NullStatBonus/wow-checkthat/pull/1158)

- New: **Login screen.** Level 10 builds the login screen from Blizzard's own files. Your hook on a Blizzard function hears the calls that Blizzard's code makes.
- Changed: **XML animation groups at level 9.** They keep their scripts, mixin and looping.

## 2026-12-25 · [`163a86f3`](https://github.com/NullStatBonus/wow-checkthat/commit/163a86f3) · [#1153](https://github.com/NullStatBonus/wow-checkthat/pull/1153)

- Changed: **Scroll lists.** An error in a list callback of your addon now fails the test. Before, the test could pass at level 9.

## 2026-12-25 · [`ac4f7431`](https://github.com/NullStatBonus/wow-checkthat/commit/ac4f7431) · [#1156](https://github.com/NullStatBonus/wow-checkthat/pull/1156)

- New: **Notes at level 9.** The run names each function your addon calls that needs Blizzard's own UI code.

## 2026-12-25 · [`35c1d6c7`](https://github.com/NullStatBonus/wow-checkthat/commit/35c1d6c7) · [#1152](https://github.com/NullStatBonus/wow-checkthat/pull/1152)

- New: **Level 10 checks.** The packaged toolkit and the daily run test level 10 on both clients.

## 2026-12-25 · [`e17c631a`](https://github.com/NullStatBonus/wow-checkthat/commit/e17c631a) · [#1151](https://github.com/NullStatBonus/wow-checkthat/pull/1151)

- New: **Level 10.** The fake client runs Blizzard's own UI code.
- Changed: **`ct test` runs level 10 by default.** Run `ct setup --ui-source` once for each game version. To test without that code, name `level = 9`.

## 2026-12-25 · [`157ac14a`](https://github.com/NullStatBonus/wow-checkthat/commit/157ac14a) · [#1150](https://github.com/NullStatBonus/wow-checkthat/pull/1150)

- New: **`ct setup --ui-source`.** It downloads Blizzard's UI code once for each game version and checks it. Later runs work without the network.

## 2026-12-25 · [`278e1a1f`](https://github.com/NullStatBonus/wow-checkthat/commit/278e1a1f) · [#1149](https://github.com/NullStatBonus/wow-checkthat/pull/1149)

- New: **Level 9 lock.** A stored list of names, values and answers fails the suite when level 9 changes by accident.
- New: **Shared level.** `CT_TEST_LEVEL` sets the level of each test that names none.

## 2026-12-25 · [`566f325d`](https://github.com/NullStatBonus/wow-checkthat/commit/566f325d) · [#1148](https://github.com/NullStatBonus/wow-checkthat/pull/1148)

- New: **Comparison with the game.** A check compares each model with game readings that the model does not use. Each difference needs a reason.

## 2026-12-25 · [`a26f0864`](https://github.com/NullStatBonus/wow-checkthat/commit/a26f0864) · [#1146](https://github.com/NullStatBonus/wow-checkthat/pull/1146)

- New: **Evidence list.** One list shows the game evidence behind each answer that two or more addon families use.

## 2026-12-25 · [`6b9a494e`](https://github.com/NullStatBonus/wow-checkthat/commit/6b9a494e) · [#1145](https://github.com/NullStatBonus/wow-checkthat/pull/1145)

- New: **Level 9 gaps.** A page lists what level 9 cannot test without Blizzard's UI code. A check keeps the page correct.

## 2026-12-25 · [`86b6fc73`](https://github.com/NullStatBonus/wow-checkthat/commit/86b6fc73) · [#1128](https://github.com/NullStatBonus/wow-checkthat/pull/1128)

- Changed: **Settings panel.** `Settings.OpenToCategory(id)` now shows the panel. Before, it stayed hidden.

## 2026-12-24 · [`042e85b2`](https://github.com/NullStatBonus/wow-checkthat/commit/042e85b2) · [#1125](https://github.com/NullStatBonus/wow-checkthat/pull/1125)

- Fixed: **Map filter.** The tooltip of a map filter entry opens again. #1123 had stopped it.

## 2026-12-24 · [`444774f9`](https://github.com/NullStatBonus/wow-checkthat/commit/444774f9) · [#1123](https://github.com/NullStatBonus/wow-checkthat/pull/1123)

- Changed: **Edit boxes and saved files.** The text region of an edit box shows new text one frame after `SetText`. Forever loads the `.bak` copy of a missing saved file, and Era starts without saved data.
- Changed: **Addon compartment on Forever.** `RegisterAddon` shows the button and its menu. Before, it did nothing.

## 2026-12-24 · [`2d1cee73`](https://github.com/NullStatBonus/wow-checkthat/commit/2d1cee73) · [#1110](https://github.com/NullStatBonus/wow-checkthat/pull/1110)

- New: **Strict check.** `ct check --strict` also fails on a skipped stage or a client without a test.

## 2026-12-24 · [`38e4775c`](https://github.com/NullStatBonus/wow-checkthat/commit/38e4775c) · [#1107](https://github.com/NullStatBonus/wow-checkthat/pull/1107)

- New: **`ct drift --format json`.** It counts the steps that pass offline and fail in the game.

## 2026-12-24 · [`639b20f4`](https://github.com/NullStatBonus/wow-checkthat/commit/639b20f4) · [#1105](https://github.com/NullStatBonus/wow-checkthat/pull/1105)

- Changed: **Checkbox sound.** A second checkbox sound right after the first is refused, as in the game.

## 2026-12-24 · [`b8640611`](https://github.com/NullStatBonus/wow-checkthat/commit/b8640611) · [#1104](https://github.com/NullStatBonus/wow-checkthat/pull/1104)

- New: **Confidence by type of claim.** The score shows what it covers and what it does not.

## 2026-12-24 · [`d9182fa1`](https://github.com/NullStatBonus/wow-checkthat/commit/d9182fa1) · [#1102](https://github.com/NullStatBonus/wow-checkthat/pull/1102)

- New: **Daily run.** GitHub runs the level 9 tests with Blizzard's UI code each day that `main` changed.
- New: **Time limits.** `CT_TIME_LIMIT` fails a test file that takes too long and lists the slowest files.

## 2026-12-24 · [`400bb25a`](https://github.com/NullStatBonus/wow-checkthat/commit/400bb25a) · [#1097](https://github.com/NullStatBonus/wow-checkthat/pull/1097)

- Fixed: **Speed.** Runs with Blizzard's code loaded can be faster. The mouse focus no longer looks at every frame.

## 2026-12-24 · [`3e969ec2`](https://github.com/NullStatBonus/wow-checkthat/commit/3e969ec2) · [#1096](https://github.com/NullStatBonus/wow-checkthat/pull/1096)

- Changed: **Replaced functions.** When your addon replaces one of ten global functions, Blizzard's handlers now use the replacement.
- Fixed: **Auction house.** Blizzard's window no longer stops with an error on Era, and it loads on Forever.

## 2026-12-24 · [`1691738b`](https://github.com/NullStatBonus/wow-checkthat/commit/1691738b) · [#1081](https://github.com/NullStatBonus/wow-checkthat/pull/1081)

- Fixed: **Browser preview.** Gradients, plain edit boxes and text shadows are drawn as set.

## 2026-12-23 · [`95c10d3d`](https://github.com/NullStatBonus/wow-checkthat/commit/95c10d3d) · [#1078](https://github.com/NullStatBonus/wow-checkthat/pull/1078)

- Fixed: **Speed.** Item data loads once for each group of tests.

## 2026-12-23 · [`379e1986`](https://github.com/NullStatBonus/wow-checkthat/commit/379e1986) · [#1076](https://github.com/NullStatBonus/wow-checkthat/pull/1076)

- New: **Shared test limit.** All test runs on one computer share a limit. `ct slots` shows the limit and its users.
- New: **CheckThat 1.8.1.** This commit introduced the addon version.

## 2026-12-23 · [`0088d450`](https://github.com/NullStatBonus/wow-checkthat/commit/0088d450) · [#1075](https://github.com/NullStatBonus/wow-checkthat/pull/1075)

- Changed: **Text width.** Color codes, links and paths have no width. Icons use their declared width. Before, a small coin icon measured 231 units.

## 2026-12-22 · [`22eb3377`](https://github.com/NullStatBonus/wow-checkthat/commit/22eb3377) · [#1064](https://github.com/NullStatBonus/wow-checkthat/pull/1064)

- New: **First test.** `ct init` writes a first test. `ct check` runs the handoff steps in order.
- New: **CheckThat 1.8.0.** This commit introduced the addon version.
- Changed: **Widget behavior.** Show and hide order, scroll ranges, edit box events and clicks match measurements from both clients.
- Changed: **Speed.** Tests with equal options share one load. A run of 20 tests takes 4.6 seconds instead of 16.9.
- Changed: **Saved values.** A reload changes infinity and not-a-number to nil.

## 2026-12-21 · [`17127545`](https://github.com/NullStatBonus/wow-checkthat/commit/17127545) · [#1055](https://github.com/NullStatBonus/wow-checkthat/pull/1055)

- Changed: **Memory.** `ct test` uses 42 to 48% less memory on a file with 40 tests.
- Changed: **Missing script handlers.** At level 9, `SetScript` raises an error when the frame type does not have that script.
- Fixed: **Taint on Forever.** `ctx.assertClean()` failed for a clean addon. It now passes.

## 2026-12-21 · [`eb9e4832`](https://github.com/NullStatBonus/wow-checkthat/commit/eb9e4832) · [#1036](https://github.com/NullStatBonus/wow-checkthat/pull/1036)

- New: **Browser timeline.** `ct test --render` shows each step of a test in the browser. `--live` accepts real clicks.
- New: **Rendered plans.** `ct check-plan --visual` checks text, clipping, position and clicks in a browser.
- New: **Auction window.** Tests can load Blizzard's auction window on demand.
- New: **CheckThat 1.6.0 to 1.7.1.** This commit introduced the addon versions.
- Changed: **Resizing.** At level 9, child controls resize with their parent.

## 2026-12-18 · [`2bc7629b`](https://github.com/NullStatBonus/wow-checkthat/commit/2bc7629b) · [#1022](https://github.com/NullStatBonus/wow-checkthat/pull/1022)

- New: **Expected absence.** A level 9 test can name a missing global and the check that proves the fallback.

## 2026-12-18 · [`a5f4d7d6`](https://github.com/NullStatBonus/wow-checkthat/commit/a5f4d7d6) · [#1014](https://github.com/NullStatBonus/wow-checkthat/pull/1014)

- Changed: **Both clients together.** Checks for Classic Era and Forever start at the same time.

## 2026-12-18 · [`2251e2de`](https://github.com/NullStatBonus/wow-checkthat/commit/2251e2de) · [#1012](https://github.com/NullStatBonus/wow-checkthat/pull/1012)

- Changed: **Suites in parallel.** CI runs three Lua groups and two Python groups at the same time.

## 2026-12-18 · [`36e86780`](https://github.com/NullStatBonus/wow-checkthat/commit/36e86780) · [#1008](https://github.com/NullStatBonus/wow-checkthat/pull/1008)

- New: **Plan check.** `ct check-plan` replays a plan on each client and checks the addon's own evidence. Each critical workflow needs a fault that the check detects.

## 2026-12-17 · [`3141d43d`](https://github.com/NullStatBonus/wow-checkthat/commit/3141d43d) · [#996](https://github.com/NullStatBonus/wow-checkthat/pull/996)

- New: **Required scenarios.** A test run names the scenarios that must pass on each client.
- New: **Planted faults.** Deliberately broken workflows prove that a test fails for the correct reason.
- New: **Source of each answer.** The report shows the source build, inferred behavior, defaults and unsupported calls.
- New: **CheckThat 1.5.0.** This commit introduced the addon version.

## 2026-12-11 · [`ac60a696`](https://github.com/NullStatBonus/wow-checkthat/commit/ac60a696) · [#491](https://github.com/NullStatBonus/wow-checkthat/pull/491)

- New: **Scroll lists.** Scroll lists build their rows and follow changes to the data.
- New: **More measured data.** Era talent tabs, item bind types, languages and the map scale come from the game.

## 2026-12-11 · [`88daadc7`](https://github.com/NullStatBonus/wow-checkthat/commit/88daadc7) · [#489](https://github.com/NullStatBonus/wow-checkthat/pull/489)

- New: **Without optional addons.** `ct test --no-optional-deps` leaves out optional dependencies.
- Changed: **Speed of taint checks.** Tests that hooked many functions ran out of time. The checks are now up to 85 times faster.
- Fixed: **Compatibility.** A test of 307 addons found many gaps in the fake client. The commit closed most of them.

## 2026-12-10 · [`839820b8`](https://github.com/NullStatBonus/wow-checkthat/commit/839820b8) · [#488](https://github.com/NullStatBonus/wow-checkthat/pull/488)

- New: **Late server replies.** With `delayedServer = true`, vendor and bag changes wait for `ctx.settle()`.
- New: **Minimum confidence.** `ct test --confidence-min` fails a run with a score that is too low.
- Changed: **Reload.** Changed money and bags stay after `ctx.reload()`.

## 2026-12-10 · [`4eacd816`](https://github.com/NullStatBonus/wow-checkthat/commit/4eacd816) · [#487](https://github.com/NullStatBonus/wow-checkthat/pull/487)

- New: **Player input.** Tests can click, hover, type, press keys, drag and scroll.
- New: **Vendor trades.** Buying and selling changes the money and bags and sends the matching events.
- New: **Confidence.** `ct test --confidence` gives each client a score of HIGH, PARTIAL or LOW.
- New: **Clean check.** `ctx.assertClean()` fails when the addon caused taint.

## 2026-12-10 · [`f80e05d2`](https://github.com/NullStatBonus/wow-checkthat/commit/f80e05d2) · [#486](https://github.com/NullStatBonus/wow-checkthat/pull/486)

- New: **Blocked actions.** A protected call in combat is blocked and sends `ADDON_ACTION_BLOCKED`.
- New: **Fault check.** `ct mutate` changes the addon's code and shows which changes no test noticed.
- New: **Menus and sliders.** Dropdown menus and stepped sliders answer clicks.

## 2026-12-10 · [`2120ecb3`](https://github.com/NullStatBonus/wow-checkthat/commit/2120ecb3) · [#485](https://github.com/NullStatBonus/wow-checkthat/pull/485)

- New: **Watch mode.** `ct test --watch` runs the tests again when a Lua, TOC or XML file changes.
- New: **Secret values on Forever.** Health and power can be secret values, as on Forever.
- New: **CheckThat 1.4.0.** This commit introduced the addon version.
- Changed: **Speed.** Tests restore a stored client instead of building a new one.

## 2026-12-09 · [`27bac0fc`](https://github.com/NullStatBonus/wow-checkthat/commit/27bac0fc) · [#483](https://github.com/NullStatBonus/wow-checkthat/pull/483)

- Fixed: **Settings values.** `Settings.GetValue` returned nil for a registered setting. It now returns the value.

## 2026-12-09 · [`c89337e2`](https://github.com/NullStatBonus/wow-checkthat/commit/c89337e2) · [#482](https://github.com/NullStatBonus/wow-checkthat/pull/482)

- Fixed: **Installed addons.** A test of 145 installed addons found errors in textures, item links and unit names. They are corrected.

## 2026-12-09 · [`d271c71e`](https://github.com/NullStatBonus/wow-checkthat/commit/d271c71e) · [#481](https://github.com/NullStatBonus/wow-checkthat/pull/481)

- New: **Tests in parallel.** `ct test --jobs N` runs files at the same time. `--fail-fast` stops at the first failure.
- New: **Strict mode.** `--strict` fails on handled errors and on calls without a model.
- New: **Reports.** `--format json` and `--format junit` write results for other tools.

## 2026-12-09 · [`504b5d10`](https://github.com/NullStatBonus/wow-checkthat/commit/504b5d10) · [#472](https://github.com/NullStatBonus/wow-checkthat/pull/472)

- New: **Budgets.** A test limits saved data, frames, events and `OnUpdate` handlers over repeated runs.
- New: **CheckThat 1.3.1.** This commit introduced the addon version.
- Changed: **Bank.** The bank answers its measured number of slots: 24 on Era and 32 on Forever.

## 2026-12-08 · [`6a5e4efc`](https://github.com/NullStatBonus/wow-checkthat/commit/6a5e4efc) · [#471](https://github.com/NullStatBonus/wow-checkthat/pull/471)

- Fixed: **Quests and templates.** The selected quest, `QUEST_ACCEPTED` and template values were wrong. They now follow each client.

## 2026-12-08 · [`c25ca1ed`](https://github.com/NullStatBonus/wow-checkthat/commit/c25ca1ed) · [#470](https://github.com/NullStatBonus/wow-checkthat/pull/470)

- Changed: **Speed of the test suite.** The build makes only the plans that changed. The Python gate tests use more processor cores.

## 2026-12-08 · [`3c0427c6`](https://github.com/NullStatBonus/wow-checkthat/commit/3c0427c6) · [#467](https://github.com/NullStatBonus/wow-checkthat/pull/467)

- New: **Auras.** The aura helper functions follow each client's own code.
- New: **Item put-down.** Putting an item into a bag slot sends the measured events.

## 2026-12-08 · [`8f9679ee`](https://github.com/NullStatBonus/wow-checkthat/commit/8f9679ee) · [#465](https://github.com/NullStatBonus/wow-checkthat/pull/465)

- Fixed: **Script time limit.** Code that had run before was not counted, so the result depended on test order. It now counts.

## 2026-12-07 · [`f7815d9f`](https://github.com/NullStatBonus/wow-checkthat/commit/f7815d9f) · [#463](https://github.com/NullStatBonus/wow-checkthat/pull/463)

- Changed: **Item pick-up.** A pick-up sends the cursor and lock events in the measured order.

## 2026-12-07 · [`0f15e15d`](https://github.com/NullStatBonus/wow-checkthat/commit/0f15e15d) · [#429](https://github.com/NullStatBonus/wow-checkthat/pull/429)

- New: **Names of talents and skills.** The measured data includes the names of Era specializations, talents and skill lines.

## 2026-12-06 · [`45c1ab99`](https://github.com/NullStatBonus/wow-checkthat/commit/45c1ab99) · [#428](https://github.com/NullStatBonus/wow-checkthat/pull/428)

- Fixed: **Levels 7 and 8.** New measurements had changed their answers. These levels answer as before.

## 2026-12-06 · [`8d95f3a4`](https://github.com/NullStatBonus/wow-checkthat/commit/8d95f3a4) · [#427](https://github.com/NullStatBonus/wow-checkthat/pull/427)

- Changed: **Measured answers.** About 60 answers at level 9 now come from measurements on Era and Forever. Before, they were chosen.

## 2026-12-06 · [`0816e0c9`](https://github.com/NullStatBonus/wow-checkthat/commit/0816e0c9) · [#426](https://github.com/NullStatBonus/wow-checkthat/pull/426)

- New: **Measurement session.** CTProbe reads all known gaps in one session for each client.

## 2026-12-06 · [`b5a987db`](https://github.com/NullStatBonus/wow-checkthat/commit/b5a987db) · [#421](https://github.com/NullStatBonus/wow-checkthat/pull/421)

- New: **Level 9.** Each documented game call without a model gives a typed default answer. The report marks it.
- New: **Character state.** `ctx.character` and `ctx.state` set gear, bags, auras and group, and send the matching events.
- New: **Frames keep their state.** A getter gives the value that a setter put.
- New: **Blizzard's UI code.** Tests can run Blizzard's helper code from your copy.
- New: **Recorded game data.** Tests use the items, spells, atlases and talents that `/ctp collect` records.
- New: **CheckThat 1.3.0.** This commit introduced the addon version.
- Changed: **Default level.** `ct test` runs level 9. Name `level = 8` or `level = 7` to keep older answers.

## 2026-12-05 · [`8ed96c33`](https://github.com/NullStatBonus/wow-checkthat/commit/8ed96c33) · [#384](https://github.com/NullStatBonus/wow-checkthat/pull/384)

- New: **Fonts and item colors.** The client data includes fonts, item quality colors and build values from both games.

## 2026-12-05 · [`6e718c57`](https://github.com/NullStatBonus/wow-checkthat/commit/6e718c57) · [#382](https://github.com/NullStatBonus/wow-checkthat/pull/382)

- New: **Maps and spells.** Level 8 answers with maps and spells recorded on both clients.

## 2026-12-05 · [`65e61fae`](https://github.com/NullStatBonus/wow-checkthat/commit/65e61fae) · [#381](https://github.com/NullStatBonus/wow-checkthat/pull/381)

- New: **Fixed client values.** `/ct census` records console defaults, fonts and answers that depend only on the build.
- New: **CheckThat 1.2.0.** This commit introduced the addon version.

## 2026-12-05 · [`b95f9ea6`](https://github.com/NullStatBonus/wow-checkthat/commit/b95f9ea6) · [#380](https://github.com/NullStatBonus/wow-checkthat/pull/380)

- New: **Map and spell recorder.** `/ctp harvest` records map and spell data that is the same for every player.

## 2026-12-05 · [`b46c45d3`](https://github.com/NullStatBonus/wow-checkthat/commit/b46c45d3) · [#379](https://github.com/NullStatBonus/wow-checkthat/pull/379)

- New: **Level 8.** Tests load an addon's dependencies and XML frames.
- New: **Default character.** Unit, group and map calls answer as an idle character in Stormwind City.
- New: **Blizzard helpers.** The fake client has event registries, pools, menus and data lists.
- Changed: **Default level.** `ct test` runs level 8. Name `level = 7` to keep older answers.

## 2026-12-05 · [`86ee49e7`](https://github.com/NullStatBonus/wow-checkthat/commit/86ee49e7) · [#378](https://github.com/NullStatBonus/wow-checkthat/pull/378)

- New: **Level 8 in plans.** A plan can ask for offline level 8.

## 2026-12-05 · [`7e81f3c4`](https://github.com/NullStatBonus/wow-checkthat/commit/7e81f3c4) · [#376](https://github.com/NullStatBonus/wow-checkthat/pull/376)

- New: **Calls without an answer.** `ct test` and `ct offline` name each game call that gave no answer.
- Fixed: **Backslashes in addon text.** A test stopped at a file that the game loads. It now gives a warning.

## 2026-12-05 · [`1f408f41`](https://github.com/NullStatBonus/wow-checkthat/commit/1f408f41) · [#366](https://github.com/NullStatBonus/wow-checkthat/pull/366)

- New: **Test settings.** Example tests prove that an addon's test settings end with the run.

## 2026-11-29 · [`10bedb6c`](https://github.com/NullStatBonus/wow-checkthat/commit/10bedb6c) · [#341](https://github.com/NullStatBonus/wow-checkthat/pull/341)

- New: **Older addon API.** A test can load CheckThat with the functions of an older API.
- Fixed: **Missing TOC.** `ct offline` gave an unclear error. It now names the missing file and its folder.

## 2026-11-29 · [`5d8fc127`](https://github.com/NullStatBonus/wow-checkthat/commit/5d8fc127) · [#308](https://github.com/NullStatBonus/wow-checkthat/pull/308)

- New: **Changed answers in a test.** `ctx.mock` changes a mocked answer during a test.
- Changed: **Level 7 as measured.** Combat drivers, item data, clicks and tooltips follow measurements from both clients.

## 2026-11-28 · [`3aa9d277`](https://github.com/NullStatBonus/wow-checkthat/commit/3aa9d277) · [#307](https://github.com/NullStatBonus/wow-checkthat/pull/307)

- New: **Dialogs.** Dialogs open, run their buttons and close on a time limit.
- New: **Chat.** `ctx.said()`, `ctx.slash()` and `ctx.sent()` test chat and commands.
- New: **Combat drivers.** Frames can follow combat and modifier keys.

## 2026-11-28 · [`133e6c08`](https://github.com/NullStatBonus/wow-checkthat/commit/133e6c08) · [#300](https://github.com/NullStatBonus/wow-checkthat/pull/300)

- New: **Level 7.** The fake client has the game's values, texts, enums, tables and named frames.
- New: **Census of values.** `/ct census` also records values, enums, frames and templates. It leaves out names of players and realms.

## 2026-11-28 · [`b078ca1d`](https://github.com/NullStatBonus/wow-checkthat/commit/b078ca1d) · [#292](https://github.com/NullStatBonus/wow-checkthat/pull/292)

- Fixed: **Regional names.** A library failed to load when a test used regional names. It now loads.

## 2026-11-28 · [`a992b817`](https://github.com/NullStatBonus/wow-checkthat/commit/a992b817) · [#283](https://github.com/NullStatBonus/wow-checkthat/pull/283)

- New: **`ct test`.** Authors can write Lua tests for their addon. Each test runs in a fresh client for Classic Era and Forever.
- New: **CheckThat 1.1.0.** This commit introduced the addon version.

## 2026-11-28 · [`2cc5cfdf`](https://github.com/NullStatBonus/wow-checkthat/commit/2cc5cfdf) · [#291](https://github.com/NullStatBonus/wow-checkthat/pull/291)

- Changed: **Client data.** Both lists come from a session without other addons. Forever gets three functions that were missing.

## 2026-11-28 · [`0719c157`](https://github.com/NullStatBonus/wow-checkthat/commit/0719c157) · [#282](https://github.com/NullStatBonus/wow-checkthat/pull/282)

- New: **Shared recordings.** `ct recordings --contribute` prints recorded calls that the bundled data does not have.

## 2026-11-28 · [`975fb4d2`](https://github.com/NullStatBonus/wow-checkthat/commit/975fb4d2) · [#279](https://github.com/NullStatBonus/wow-checkthat/pull/279)

- New: **Lua steps.** An offline plan can call Lua functions from the addon's repository.

## 2026-11-27 · [`284c7368`](https://github.com/NullStatBonus/wow-checkthat/commit/284c7368) · [#278](https://github.com/NullStatBonus/wow-checkthat/pull/278)

- New: **Mocks for any call.** A plan can mock almost every game call. Before, only a fixed list was allowed.
- New: **Your own recordings.** `/ctp record` records a read-only call in the game for use in a test.

## 2026-11-27 · [`f4d7179d`](https://github.com/NullStatBonus/wow-checkthat/commit/f4d7179d) · [#274](https://github.com/NullStatBonus/wow-checkthat/pull/274)

- New: **Toolkit.** Authors can install the offline tools without a copy of the repository.

## 2026-11-27 · [`25b98c1b`](https://github.com/NullStatBonus/wow-checkthat/commit/25b98c1b) · [#241](https://github.com/NullStatBonus/wow-checkthat/pull/241)

- New: **Shape of recorded calls.** Each recorded call is checked against its return names and types.

## 2026-11-26 · [`81ed26b3`](https://github.com/NullStatBonus/wow-checkthat/commit/81ed26b3)

- New: **Vendor, trainer and auction recordings.** CTProbe records these lists when their windows open.

## 2026-11-26 · [`66a2a832`](https://github.com/NullStatBonus/wow-checkthat/commit/66a2a832) · [#228](https://github.com/NullStatBonus/wow-checkthat/pull/228)

- New: **Replay of a finished run.** `ct replay --run` checks a plan again with the saved data of a real run.

## 2026-11-26 · [`4be0543c`](https://github.com/NullStatBonus/wow-checkthat/commit/4be0543c) · [#217](https://github.com/NullStatBonus/wow-checkthat/pull/217)

- New: **Offline against the game.** `ct drift` compares offline predictions with real runs and gives a score for each client.

## 2026-11-26 · [`7798f302`](https://github.com/NullStatBonus/wow-checkthat/commit/7798f302) · [#216](https://github.com/NullStatBonus/wow-checkthat/pull/216)

- New: **Predictions.** An offline step can name the plan step that it predicts.

## 2026-11-26 · [`bb5bd9e1`](https://github.com/NullStatBonus/wow-checkthat/commit/bb5bd9e1) · [#212](https://github.com/NullStatBonus/wow-checkthat/pull/212)

- New: **Recorded answers.** Offline runs can answer with calls recorded on Era and Forever.

## 2026-11-26 · [`d5e216a0`](https://github.com/NullStatBonus/wow-checkthat/commit/d5e216a0) · [#211](https://github.com/NullStatBonus/wow-checkthat/pull/211)

- New: **Recordings in plans.** A mock can name a recorded call.

## 2026-11-26 · [`d8678aa7`](https://github.com/NullStatBonus/wow-checkthat/commit/d8678aa7) · [#209](https://github.com/NullStatBonus/wow-checkthat/pull/209)

- Changed: **Tooltip hooks.** Era uses the tooltip script and Forever uses the data processor, as measured.

## 2026-11-26 · [`51e10a58`](https://github.com/NullStatBonus/wow-checkthat/commit/51e10a58) · [#207](https://github.com/NullStatBonus/wow-checkthat/pull/207)

- Changed: **Login and reload.** Events come in the measured order, with the measured values.

## 2026-11-26 · [`09b95007`](https://github.com/NullStatBonus/wow-checkthat/commit/09b95007) · [#206](https://github.com/NullStatBonus/wow-checkthat/pull/206)

- New: **Probe session.** CTProbe measures login events, tooltip hooks, taint and script time in one session.

## 2026-11-26 · [`25458f9c`](https://github.com/NullStatBonus/wow-checkthat/commit/25458f9c) · [#205](https://github.com/NullStatBonus/wow-checkthat/pull/205)

- Changed: **New plans.** The plan skill asks for level 6.

## 2026-11-26 · [`3c183f53`](https://github.com/NullStatBonus/wow-checkthat/commit/3c183f53) · [#204](https://github.com/NullStatBonus/wow-checkthat/pull/204)

- New: **Level 6.** A game function that an addon replaces becomes insecure and stays insecure.

## 2026-11-26 · [`6ee035fe`](https://github.com/NullStatBonus/wow-checkthat/commit/6ee035fe) · [#202](https://github.com/NullStatBonus/wow-checkthat/pull/202)

- New: **Settings from the fake client.** `ct coverage --harness` loads the addon and reads its real settings.

## 2026-11-26 · [`89d59ff3`](https://github.com/NullStatBonus/wow-checkthat/commit/89d59ff3) · [#199](https://github.com/NullStatBonus/wow-checkthat/pull/199)

- New: **Tooltip step.** An offline plan can check the lines of a tooltip.

## 2026-11-26 · [`f8464c18`](https://github.com/NullStatBonus/wow-checkthat/commit/f8464c18) · [#195](https://github.com/NullStatBonus/wow-checkthat/pull/195)

- New: **Both clients.** `ct offline --client` runs a plan on Era, Forever or both.

## 2026-11-26 · [`e7d96e2a`](https://github.com/NullStatBonus/wow-checkthat/commit/e7d96e2a) · [#193](https://github.com/NullStatBonus/wow-checkthat/pull/193)

- New: **Tooltips.** The game tooltip keeps the lines that an addon adds.

## 2026-11-26 · [`d2e483db`](https://github.com/NullStatBonus/wow-checkthat/commit/d2e483db) · [#191](https://github.com/NullStatBonus/wow-checkthat/pull/191)

- New: **Script time limit.** At level 5, a handler that runs too long fails its step.

## 2026-11-26 · [`5276f31a`](https://github.com/NullStatBonus/wow-checkthat/commit/5276f31a) · [#188](https://github.com/NullStatBonus/wow-checkthat/pull/188)

- New: **Frame templates.** A frame has the methods of its Blizzard templates. A wrong method name now fails.

## 2026-11-26 · [`51cae5a2`](https://github.com/NullStatBonus/wow-checkthat/commit/51cae5a2) · [#186](https://github.com/NullStatBonus/wow-checkthat/pull/186)

- New: **Tests and requirements.** `ct coverage --tests` shows which requirements have a unit test.

## 2026-11-26 · [`47b34f58`](https://github.com/NullStatBonus/wow-checkthat/commit/47b34f58) · [#185](https://github.com/NullStatBonus/wow-checkthat/pull/185)

- Fixed: **Libraries after a restart.** A fresh load could not register the same library again. Now it can.

## 2026-11-26 · [`794be335`](https://github.com/NullStatBonus/wow-checkthat/commit/794be335) · [#184](https://github.com/NullStatBonus/wow-checkthat/pull/184)

- New: **Clear failures.** A failed comparison names the first difference. One test can run by its name.

## 2026-11-25 · [`10f38a99`](https://github.com/NullStatBonus/wow-checkthat/commit/10f38a99) · [#172](https://github.com/NullStatBonus/wow-checkthat/pull/172)

- New: **Level 5.** The fake client has only the functions and methods that each real client has.

## 2026-11-25 · [`921df2c7`](https://github.com/NullStatBonus/wow-checkthat/commit/921df2c7) · [#168](https://github.com/NullStatBonus/wow-checkthat/pull/168)

- New: **Level 4.** An unknown event fails, as in the game. Timers run on a virtual clock.

## 2026-11-25 · [`01a35954`](https://github.com/NullStatBonus/wow-checkthat/commit/01a35954) · [#165](https://github.com/NullStatBonus/wow-checkthat/pull/165)

- New: **Level 3.** An addon loads in the game's order, with its saved data. A plan can reload.

## 2026-11-25 · [`472302f8`](https://github.com/NullStatBonus/wow-checkthat/commit/472302f8) · [#159](https://github.com/NullStatBonus/wow-checkthat/pull/159)

- New: **Client census.** `/ct census` records the functions and widgets that a game client has.
- New: **Level 2.** A plan can ask for the client version from the addon's TOC file.
- New: **Lua 5.1 check.** Offline runs find code that the game's Lua cannot load or reads differently.
- New: **CheckThat 0.21.0.** This commit introduced the addon version.

## 2026-11-25 · [`75055985`](https://github.com/NullStatBonus/wow-checkthat/commit/75055985) · [#138](https://github.com/NullStatBonus/wow-checkthat/pull/138)

- New: **Offline tools for authors.** The skills include the replay and the offline runner. They work without a copy of the repository.
- New: **Replay on both clients.** A plan of any addon replays on both clients before a player runs it.

## 2026-11-25 · [`e84f183c`](https://github.com/NullStatBonus/wow-checkthat/commit/e84f183c) · [#136](https://github.com/NullStatBonus/wow-checkthat/pull/136)

- Fixed: **Libraries from XML.** The runner did not follow `embeds.xml`, so some addons never started. It now loads those files.

## 2026-11-24 · [`e4902a32`](https://github.com/NullStatBonus/wow-checkthat/commit/e4902a32) · [#109](https://github.com/NullStatBonus/wow-checkthat/pull/109)

- New: **First taint measurement.** Forever shows that a replaced function stays insecure after an addon restores it.

## 2026-11-24 · [`91fc4a89`](https://github.com/NullStatBonus/wow-checkthat/commit/91fc4a89) · [#108](https://github.com/NullStatBonus/wow-checkthat/pull/108)

- New: **Offline steps in a plan.** A plan can hold mocks, calls and events. `ct offline` runs them without the game.
- New: **CheckThat 0.18.0.** This commit introduced the addon version.

## 2026-11-24 · [`d82bd9d0`](https://github.com/NullStatBonus/wow-checkthat/commit/d82bd9d0) · [#106](https://github.com/NullStatBonus/wow-checkthat/pull/106)

- New: **Checks against saved data.** `ct replay --sv` runs the log and fact checks of a plan on saved files.

## 2026-11-24 · [`7b4a6e81`](https://github.com/NullStatBonus/wow-checkthat/commit/7b4a6e81) · [#104](https://github.com/NullStatBonus/wow-checkthat/pull/104)

- New: **Offline runner.** A prototype loads an addon in the fake client with mocked game calls. It checks returns, errors and events.

## 2026-11-24 · [`0d15d6bc`](https://github.com/NullStatBonus/wow-checkthat/commit/0d15d6bc) · [#101](https://github.com/NullStatBonus/wow-checkthat/pull/101)

- New: **Plan replay.** A script plays a whole plan in the fake client before a player runs it.
- New: **CheckThat 0.17.0.** This commit introduced the addon version.

## 2026-11-23 · [`d69f00ff`](https://github.com/NullStatBonus/wow-checkthat/commit/d69f00ff) · [#58](https://github.com/NullStatBonus/wow-checkthat/pull/58)

- New: **Combat.** The fake client has protected frames. A forbidden change in combat raises an error.

## 2026-11-22 · [`6dcf11d0`](https://github.com/NullStatBonus/wow-checkthat/commit/6dcf11d0)

- New: **Fake client.** The first test harness loads CheckThat outside the game with plain Lua.
