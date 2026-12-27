# CheckThat — Offline test changelog

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

This page lists what changes for the offline tests: `ct test`, `ct offline` and the fake client. The [addon changelog](../CHANGELOG.md) lists what players see in the game.

A level sets how closely the fake client follows the game. A test keeps its level with `{ level = 9 }`. A correction can still change an answer inside a level: those entries start with **Can change a result**. See [Test your addon's Lua](addon-tests.md) for how to use each feature.

## Unreleased (after 1.8.1)

Each section is one merged commit, newest first. Merges that change nothing for your tests are left out. A pull request adds its own section at the top, without a commit link; the next one fills in that link.

### Fewer frames at level 10 on Forever

2026-12-27 · [#1197](https://github.com/NullStatBonus/wow-checkthat/pull/1197)

- **Fixed:** *Speed.* Each bag event made about 20 new frames that stayed. A long test got slower and slower.

### Faster long waits

2026-12-27 · [#1193](https://github.com/NullStatBonus/wow-checkthat/pull/1193)

- **Fixed:** *Speed.* `ctx.advance(3600)` runs several times faster. The clock looks only at frames that have had an `OnUpdate` script.

### Mail attachments wait for the server

2026-12-27 · commit [`af318de1`](https://github.com/NullStatBonus/wow-checkthat/commit/af318de1) · [#1192](https://github.com/NullStatBonus/wow-checkthat/pull/1192)

- **Can change a result:** *Mail attachments with the shared server.* An attached stack stays in its bag slot, locked, until the server takes it. Before, it left the bag at once.

### False failures at level 10

2026-12-27 · commit [`3ba7c955`](https://github.com/NullStatBonus/wow-checkthat/commit/3ba7c955) · [#1191](https://github.com/NullStatBonus/wow-checkthat/pull/1191)

- **Can change a result:** *Taint at level 10.* `ctx.assertClean()` no longer fails for a global that Blizzard's own code writes. It still fails when your addon or test called that code.
- **Can change a result:** *Blizzard's numbers and texts at level 10.* An addon reads the value that Blizzard's code wrote last. Before, it read an old one.
- **Can change a result:** *Chat and tooltips at level 10.* `ctx.said()` hears the chat windows that the login built. On Forever, an addon's tooltip callbacks run again.
- **New:** *Time limit.* `CT_TEST_TIMEOUT` sets how many seconds a test file can run. The default stays 300.

### Offline level 11

2026-12-27 · commit [`64b32c86`](https://github.com/NullStatBonus/wow-checkthat/commit/64b32c86) · [#1187](https://github.com/NullStatBonus/wow-checkthat/pull/1187)

- **New:** *Level 11, only when you ask for it.* It is level 10 with a server that replies later. A test fails when the addon reads money or bags right after a request.

### Game windows at level 10

2026-12-27 · commit [`9a64a2a4`](https://github.com/NullStatBonus/wow-checkthat/commit/9a64a2a4) · [#1185](https://github.com/NullStatBonus/wow-checkthat/pull/1185)

- **New:** *Game windows at level 10.* Each window that two or more addon families use opens and closes on both clients.- **Fixed:** *Forever windows at level 10.* The bank window opens, and events reach the windows that use the game's event routing.

### Group finder, battlegrounds, duels and summons

2026-12-27 · commit [`90d26781`](https://github.com/NullStatBonus/wow-checkthat/commit/90d26781) · [#1183](https://github.com/NullStatBonus/wow-checkthat/pull/1183)

- **New:** The shared server answers the group finder, battlegrounds, duels and summons.

### Chat, channels and addon messages

2026-12-27 · commit [`55fac526`](https://github.com/NullStatBonus/wow-checkthat/commit/55fac526) · [#1182](https://github.com/NullStatBonus/wow-checkthat/pull/1182)

- **New:** The shared server answers chat, channels and addon messages.

### Groups and guilds

2026-12-27 · commit [`39c9428f`](https://github.com/NullStatBonus/wow-checkthat/commit/39c9428f) · [#1181](https://github.com/NullStatBonus/wow-checkthat/pull/1181)

- **New:** The shared server answers group and guild requests.

### Trades

2026-12-26 · commit [`ae528bab`](https://github.com/NullStatBonus/wow-checkthat/commit/ae528bab) · [#1180](https://github.com/NullStatBonus/wow-checkthat/pull/1180)

- **New:** The shared server answers trades.

### Secret values

2026-12-26 · commit [`04ebf845`](https://github.com/NullStatBonus/wow-checkthat/commit/04ebf845) · [#1177](https://github.com/NullStatBonus/wow-checkthat/pull/1177)

- **New:** *Secret values.* With `secrets = true`, a test fails when the addon makes a decision on a secret value.

### Auction house

2026-12-26 · commit [`3686b89a`](https://github.com/NullStatBonus/wow-checkthat/commit/3686b89a) · [#1174](https://github.com/NullStatBonus/wow-checkthat/pull/1174)

- **New:** The shared server answers auction house requests.

### Anchored text and tooltip lines

2026-12-26 · commit [`6abb30c7`](https://github.com/NullStatBonus/wow-checkthat/commit/6abb30c7) · [#1173](https://github.com/NullStatBonus/wow-checkthat/pull/1173)

- **Can change a result:** *Tooltip lines.* A frame with a field named `lines` is no longer taken for a tooltip.
- **Fixed:** *Browser preview.* Text anchored to a label no longer overlaps it. A chain of more than 25 anchors now gets its place.

### Combat

2026-12-26 · commit [`64765452`](https://github.com/NullStatBonus/wow-checkthat/commit/64765452) · [#1171](https://github.com/NullStatBonus/wow-checkthat/pull/1171)

- **New:** The shared server answers casts, kills, death and revival.

### Recorded event orders

2026-12-26 · commit [`429ee02e`](https://github.com/NullStatBonus/wow-checkthat/commit/429ee02e) · [#1169](https://github.com/NullStatBonus/wow-checkthat/pull/1169)

- **New:** *Recorded event orders.* With the shared server, events can come in an order that a recording showed. `ctx.server.orders(kind)` lists the orders and their sources.

### Measured answers

2026-12-26 · commit [`bf028b57`](https://github.com/NullStatBonus/wow-checkthat/commit/bf028b57) · [#1167](https://github.com/NullStatBonus/wow-checkthat/pull/1167)

- **Can change a result:** *Measured answers.* Several answers now match recordings from the game, such as `GetTalentLink` on Era. A reload also closes the vendor, mail and trainer windows.

### One-player requests

2026-12-25 · commit [`cad497c0`](https://github.com/NullStatBonus/wow-checkthat/commit/cad497c0) · [#1162](https://github.com/NullStatBonus/wow-checkthat/pull/1162)

- **New:** The shared server answers every request that needs only one player.

### Shared server

2026-12-25 · commit [`dc4e4122`](https://github.com/NullStatBonus/wow-checkthat/commit/dc4e4122) · [#1161](https://github.com/NullStatBonus/wow-checkthat/pull/1161)

- **New:** *Shared server.* The `server` option and `ctx.server` make a reply late, lost, refused or out of order. It starts with vendor purchases.

### Faster level 10

2026-12-25 · commit [`25488551`](https://github.com/NullStatBonus/wow-checkthat/commit/25488551) · [#1159](https://github.com/NullStatBonus/wow-checkthat/pull/1159)

- **Fixed:** *Speed.* Level 10 logs in faster. An open world map also takes less time.

### Blizzard's login screen at level 10

2026-12-25 · commit [`300004cc`](https://github.com/NullStatBonus/wow-checkthat/commit/300004cc) · [#1158](https://github.com/NullStatBonus/wow-checkthat/pull/1158)

- **New:** *Login screen.* Level 10 builds the login screen from Blizzard's own files. Your hook on a Blizzard function hears the calls that Blizzard's code makes.
- **Can change a result:** *XML animation groups at level 9.* They keep their scripts, mixin and looping.

### Errors in scroll lists

2026-12-25 · commit [`163a86f3`](https://github.com/NullStatBonus/wow-checkthat/commit/163a86f3) · [#1153](https://github.com/NullStatBonus/wow-checkthat/pull/1153)

- **Can change a result:** *Scroll lists.* An error in a list callback of your addon now fails the test. Before, the test could pass at level 9.

### Notes at level 9

2026-12-25 · commit [`ac4f7431`](https://github.com/NullStatBonus/wow-checkthat/commit/ac4f7431) · [#1156](https://github.com/NullStatBonus/wow-checkthat/pull/1156)

- **New:** *Notes at level 9.* The run names each function your addon calls that needs Blizzard's own UI code.

### Offline level 10

2026-12-25 · commit [`e17c631a`](https://github.com/NullStatBonus/wow-checkthat/commit/e17c631a) · [#1151](https://github.com/NullStatBonus/wow-checkthat/pull/1151)

- **Can change a result:** *`ct test` runs level 10 by default.* Run `ct setup --ui-source` once for each game version, or name `level = 9`.
- **New:** *Level 10.* The fake client runs Blizzard's own UI code.

### Download of Blizzard's UI code

2026-12-25 · commit [`157ac14a`](https://github.com/NullStatBonus/wow-checkthat/commit/157ac14a) · [#1150](https://github.com/NullStatBonus/wow-checkthat/pull/1150)

- **New:** *`ct setup --ui-source`.* It downloads Blizzard's UI code once for each game version and checks it. Later runs work without the network.

### Settings panel

2026-12-25 · commit [`86b6fc73`](https://github.com/NullStatBonus/wow-checkthat/commit/86b6fc73) · [#1128](https://github.com/NullStatBonus/wow-checkthat/pull/1128)

- **Can change a result:** *Settings panel.* `Settings.OpenToCategory(id)` now shows the panel. Before, it stayed hidden.

### Map filter tooltips

2026-12-24 · commit [`042e85b2`](https://github.com/NullStatBonus/wow-checkthat/commit/042e85b2) · [#1125](https://github.com/NullStatBonus/wow-checkthat/pull/1125)

- **Fixed:** *Map filter.* The tooltip of a map filter entry opens again. #1123 had stopped it.

### Edit boxes, saved files and the addon compartment

2026-12-24 · commit [`444774f9`](https://github.com/NullStatBonus/wow-checkthat/commit/444774f9) · [#1123](https://github.com/NullStatBonus/wow-checkthat/pull/1123)

- **Can change a result:** *Edit boxes and saved files.* The text region of an edit box shows new text one frame after `SetText`. Forever loads the `.bak` copy of a missing saved file, and Era starts without saved data.
- **Can change a result:** *Addon compartment on Forever.* `RegisterAddon` shows the button and its menu. Before, it did nothing.

### Strict check

2026-12-24 · commit [`2d1cee73`](https://github.com/NullStatBonus/wow-checkthat/commit/2d1cee73) · [#1110](https://github.com/NullStatBonus/wow-checkthat/pull/1110)

- **New:** *Strict check.* `ct check --strict` also fails on a skipped stage or a client without a test.

### Offline results against game results

2026-12-24 · commit [`38e4775c`](https://github.com/NullStatBonus/wow-checkthat/commit/38e4775c) · [#1107](https://github.com/NullStatBonus/wow-checkthat/pull/1107)

- **New:** *`ct drift --format json`.* It counts the steps that pass offline and fail in the game.

### One recorded session in each game

2026-12-24 · commit [`639b20f4`](https://github.com/NullStatBonus/wow-checkthat/commit/639b20f4) · [#1105](https://github.com/NullStatBonus/wow-checkthat/pull/1105)

- **Can change a result:** *Checkbox sound.* A second checkbox sound right after the first is refused, as in the game.

### Confidence by type of claim

2026-12-24 · commit [`b8640611`](https://github.com/NullStatBonus/wow-checkthat/commit/b8640611) · [#1104](https://github.com/NullStatBonus/wow-checkthat/pull/1104)

- **New:** *Confidence by type of claim.* The score shows what it covers and what it does not.

### Faster mouse focus

2026-12-24 · commit [`400bb25a`](https://github.com/NullStatBonus/wow-checkthat/commit/400bb25a) · [#1097](https://github.com/NullStatBonus/wow-checkthat/pull/1097)

- **Fixed:** *Speed.* Runs with Blizzard's code loaded can be faster. The mouse focus no longer looks at every frame.

### Level 9 with Blizzard's UI code

2026-12-24 · commit [`3e969ec2`](https://github.com/NullStatBonus/wow-checkthat/commit/3e969ec2) · [#1096](https://github.com/NullStatBonus/wow-checkthat/pull/1096)

- **Fixed:** *Auction house.* Blizzard's window no longer stops with an error on Era, and it loads on Forever.
- **Can change a result:** *Replaced functions.* When your addon replaces one of ten global functions, Blizzard's handlers now use the replacement.

### Browser preview

2026-12-24 · commit [`1691738b`](https://github.com/NullStatBonus/wow-checkthat/commit/1691738b) · [#1081](https://github.com/NullStatBonus/wow-checkthat/pull/1081)

- **Fixed:** *Browser preview.* Gradients, plain edit boxes and text shadows are drawn as set.

### Item data

2026-12-23 · commit [`95c10d3d`](https://github.com/NullStatBonus/wow-checkthat/commit/95c10d3d) · [#1078](https://github.com/NullStatBonus/wow-checkthat/pull/1078)

- **Fixed:** *Speed.* Item data loads once for each group of tests.

## Earlier releases

These entries come from the addon changelog. It has no offline test entries after 1.4.0, so changes from 1.5.0 to 1.8.1 are not listed.

### 1.4.0

- New: **Watch mode.** `ct test --watch` runs the tests again when a Lua, TOC or XML file changes.

### 1.3.0

- Changed: **`ct test` runs level 9 by default.** Name `level = 8` or `level = 7` to keep older answers.
- New: **Level 9.** Each documented game call without a model gives a typed default answer. The report marks it.
- New: **Character state.** `ctx.character` and `ctx.state` set gear, bags, auras and group, and send the matching events.
- New: **Frames keep their state.** A getter gives the value that a setter put.
- New: **Blizzard's UI code.** Tests can run Blizzard's helper code from your copy.
- New: **More recorded game data.** Tests use the items, spells, atlases and talents that `/ctp collect` records.

### 1.2.0

- New: **Level 8.** Tests load an addon's dependencies and XML frames.
- New: **Calls without an answer.** `ct test` and `ct offline` name each game call that gave no answer.
- New: **Recorded maps and spells.** Tests use what `/ctp harvest` records.
- Fixed: **Backslashes in addon text.** A test no longer stops at a file that the game loads. It gives a warning.

### 1.0.0

- New: **Client surface.** A plan can ask for the client version from the addon's TOC file.
- New: **Lua 5.1 check.** Offline runs find code that the game's Lua cannot load or reads differently.
