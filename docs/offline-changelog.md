# CheckThat — Offline test changelog

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

This page lists what changes for the offline tests: `ct test`, `ct offline` and the fake client. The [addon changelog](../CHANGELOG.md) lists what players see in the game.

A level sets how closely the fake client follows the game. A test keeps its level with `{ level = 9 }`. A correction can still change an answer inside a level. Each section lists those under **Can change a result**. See [Test your addon's Lua](addon-tests.md) for how to use each feature.

## Unreleased (after 1.8.1)

### Can change a result

- **`ct test` runs level 10 by default** ([#1151](https://github.com/NullStatBonus/wow-checkthat/pull/1151)). Run `ct setup --ui-source` once for each game version, or name `level = 9`.
- **Scroll lists** ([#1153](https://github.com/NullStatBonus/wow-checkthat/pull/1153)). An error in a list callback of your addon now fails the test. Before, the test could pass at level 9.
- **Measured answers** ([#1167](https://github.com/NullStatBonus/wow-checkthat/pull/1167)). Several answers now match recordings from the game, such as `GetTalentLink` on Era. A reload also closes the vendor, mail and trainer windows.
- **Edit boxes and saved files** ([#1123](https://github.com/NullStatBonus/wow-checkthat/pull/1123)). The text region of an edit box shows new text one frame after `SetText`. Forever loads the `.bak` copy of a missing saved file, and Era starts without saved data.
- **Settings panel** ([#1128](https://github.com/NullStatBonus/wow-checkthat/pull/1128)). `Settings.OpenToCategory(id)` now shows the panel. Before, it stayed hidden.
- **Taint at level 10** ([#1188](https://github.com/NullStatBonus/wow-checkthat/issues/1188)). `ctx.assertClean()` no longer fails for a global that Blizzard's own code writes. It still fails when your addon or test called that code.
- **Blizzard's numbers and texts at level 10** ([#1188](https://github.com/NullStatBonus/wow-checkthat/issues/1188)). An addon reads the value that Blizzard's code wrote last. Before, it read an old one.
- **Chat and tooltips at level 10** ([#1188](https://github.com/NullStatBonus/wow-checkthat/issues/1188)). `ctx.said()` hears the chat windows that the login built. On Forever, an addon's tooltip callbacks run again.
- **Mail attachments with the shared server** ([#1168](https://github.com/NullStatBonus/wow-checkthat/issues/1168)). An attached stack stays in its bag slot, locked, until the server takes it. Before, it left the bag at once.
- **Tooltip lines** ([#1173](https://github.com/NullStatBonus/wow-checkthat/pull/1173)). A frame with a field named `lines` is no longer taken for a tooltip.

### New

- **Level 10** ([#1151](https://github.com/NullStatBonus/wow-checkthat/pull/1151), [#1158](https://github.com/NullStatBonus/wow-checkthat/pull/1158), [#1185](https://github.com/NullStatBonus/wow-checkthat/pull/1185)). The fake client runs Blizzard's own UI code and builds the login screen from it. Your hook on a Blizzard function hears the calls that Blizzard's code makes.
- **Level 11, only when you ask for it** ([#1187](https://github.com/NullStatBonus/wow-checkthat/pull/1187)). It is level 10 with a server that replies later. A test fails when the addon reads money or bags right after a request.
- **Shared server** ([#1161](https://github.com/NullStatBonus/wow-checkthat/pull/1161)). The `server` option and `ctx.server` make a reply late, lost, refused or out of order. It covers [one-player requests](https://github.com/NullStatBonus/wow-checkthat/pull/1162), [combat](https://github.com/NullStatBonus/wow-checkthat/pull/1171), the [auction house](https://github.com/NullStatBonus/wow-checkthat/pull/1174), [trades](https://github.com/NullStatBonus/wow-checkthat/pull/1180), [groups and guilds](https://github.com/NullStatBonus/wow-checkthat/pull/1181), [chat](https://github.com/NullStatBonus/wow-checkthat/pull/1182), and the [group finder, battlegrounds, duels and summons](https://github.com/NullStatBonus/wow-checkthat/pull/1183).
- **Recorded event orders** ([#1169](https://github.com/NullStatBonus/wow-checkthat/pull/1169)). With the shared server, events can come in an order that a recording showed. `ctx.server.orders(kind)` lists the orders and their sources.
- **Secret values** ([#1177](https://github.com/NullStatBonus/wow-checkthat/pull/1177)). With `secrets = true`, a test fails when the addon makes a decision on a secret value.
- **Notes at level 9** ([#1156](https://github.com/NullStatBonus/wow-checkthat/pull/1156)). The run names each function your addon calls that needs Blizzard's own UI code.
- **Confidence by type of claim** ([#1104](https://github.com/NullStatBonus/wow-checkthat/pull/1104)). The score shows what it covers and what it does not.
- **Time limit** ([#1188](https://github.com/NullStatBonus/wow-checkthat/issues/1188)). `CT_TEST_TIMEOUT` sets how many seconds a test file can run. The default stays 300.
- **Strict check** ([#1110](https://github.com/NullStatBonus/wow-checkthat/pull/1110)). `ct check --strict` also fails on a skipped stage or a client without a test.

### Fixed

- **Browser preview** ([#1081](https://github.com/NullStatBonus/wow-checkthat/pull/1081), [#1173](https://github.com/NullStatBonus/wow-checkthat/pull/1173)). Gradients, plain edit boxes and text shadows are drawn as set. Text anchored to a label no longer overlaps it.
- **Speed** ([#1078](https://github.com/NullStatBonus/wow-checkthat/pull/1078), [#1097](https://github.com/NullStatBonus/wow-checkthat/pull/1097), [#1159](https://github.com/NullStatBonus/wow-checkthat/pull/1159)). Item data loads once for each group of tests, and level 10 runs faster.
- **Long waits** ([#1193](https://github.com/NullStatBonus/wow-checkthat/pull/1193)). `ctx.advance(3600)` runs about ten times faster on Classic Era. The clock looks only at frames that have an `OnUpdate` script.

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
