# Offline plan checks and recordings

In addition to standalone Lua unit tests ([Test your addon's Lua](addon-tests.md)), a CheckThat plan YAML can include an `offline:` block that loads your addon's TOC files in the fake WoW client, runs scripted checks and Lua hooks, and replays real WoW API calls captured with CTProbe.

All commands below use `ct` ([Set up the tools](setup.md)) and need LuaJIT (except `ct recordings`, which needs only Python).

## Check addon code offline

Add a top-level `offline:` block to your plan YAML and run it with `ct offline`:

```sh
ct offline plans/myaddon.yaml --addons . --client both
ct offline plans/myaddon.yaml --addons . --client both -o build/offline.xml
```

- **Where `--addons` points.** Pass `--addons .` when running from the folder that holds your addon folder. By default, `--addons` points to the folder above the CheckThat repository in a git checkout, or to the folder above your current working directory when running from an installed copy. Paths in `toc`, `tocs`, `hooks`, and `recordings` cannot escape `--addons` with `..`. When the TOC a path names is not there, `ct offline` exits 2 with `offline.toc <path> was not found under --addons <folder>` (or `offline.tocs.<client>` with `--client`).
- **Clients and builds.** Declare `tocs: { era: ..., forever: ... }` and pass `--client era`, `--client forever`, or `--client both` (`both` prefixes each case with `era:` or `forever:`). Without `--client`, `ct offline` runs `offline.toc` once. Pass `--build <build>` on a single-client run when several local census builds share an interface and you want to split the nil-read report by build.
- **Output and exit codes.** `ct offline` prints JUnit XML (or writes it to `-o`), prints the nil-read report, Lua 5.1 warnings and the [answered-nothing report](#answered-nothing-report), and exits `0` on pass, `1` on a failed step, or `2` when the plan has no `offline:` block or cannot start.
- **Compiled plans.** `ct compile` strips the `offline:` block completely, so WoW never receives it and editing it does not change the plan digest.
- **Trust.** `ct offline` runs your addon's Lua with your user permissions. Only run it on addons and plans you trust.

```yaml
offline:
  toc: MyAddon/MyAddon_Vanilla.toc
  level: 9
  tocs:
    era: MyAddon/MyAddon_Vanilla.toc
    forever: MyAddon/MyAddon_Camelot.toc
  mocks:
    C_Item.GetItemInfo:
    - { args: [6948], returns: [Hearthstone] }
    - { returns: [Other Item] }
  steps:
  - label: Name comes from the mock
    call: { addon: MyAddon, entry: item_name, args: [6948] }
    returns: [Hearthstone]
  - { event: { name: BAG_UPDATE, args: [0] } }
  - { mockCalls: { api: C_Item.GetItemInfo, count: 1 } }
```

Always declare `level: 9` on new offline blocks. At `level: 9`, an offline block can use everything level 8 gives (below), and:

- **Level 9 answers.** A documented game function that nothing models answers a typed default (a number 0, a boolean false, an empty string, or nil for a nilable value or a table), and the answered-nothing report marks such a call `(typed default)`: the step ran on a chosen value, so mock or record the call when a step depends on its answer. An idle character has bags (the 16-slot backpack) and no skill lines. A timer made inside a timer callback runs in the next frame, also with 0 seconds. An addon's virtual `<Font>` becomes a named font object. The census's child keys and the deeper keys of its frames are frames, about 1,300 more of Blizzard's templates are built, and `WorldMapFrame` has data providers and pins. Curve objects (`C_CurveUtil`), `ScrollBox` tree views, `BackdropTemplateMixin`, `MenuUtil`, `AnchorUtil`, the `Spell` mixin, `GameTooltip:IsOwned`, a `ScrollingMessageFrame`'s font methods and any TOC field from `GetAddOnMetadata` (the key in any case) work. More Blizzard Lua helpers (such as `UIDropDownMenu`, `FauxScrollFrame` and `AuraUtil`) and more idle-character answers (such as cooldowns, experience, spellbook tabs and key bindings) are added at this level too. A run warns about a template no data knows. Docs: [contracts.md](contracts.md#fake-client-at-offline-level-9-2026-12-05).

At `level: 8` an offline block can use:

- **Your addon's dependencies and XML.** Each addon your TOC names in `## Dependencies`, `## RequiredDeps` or `## OptionalDeps` loads first, from its folder beside yours under `--addons`, with its own `ADDON_LOADED` (CheckThat and Blizzard's addons are left out). A required one that is missing fails the load step; a missing optional one is skipped; a dependency whose file raises leaves a warning and the addon loads on, as in the game. A TOC path may reach a sibling addon folder (`../MyAddonLib/core.xml`), a file the TOC lists and the disk lacks is skipped with a warning, as the game does, and the TOC's `[Family]`, `[Game]` and `[TextLocale]` variables and `[AllowLoadGameType ...]`, `[ExcludeLoadGameType ...]` and `[AllowLoadTextLocale ...]` conditions apply (Era is `Vanilla` in the `Classic` family, Forever `Camelot` in `Mainline`, locale `enUS`). Your XML files' frames (made through `CreateFrame`, so they get events), virtual templates, `<KeyValues>`, children by `parentKey`, inline handlers and `<Script>` bodies load in order (a frame's own `OnLoad` replaces its template's unless it says `inherit="prepend"` or `"append"`; a handler that does not compile is left out with a warning), and a frame made from one of Blizzard's templates gets its children and mixins (`SearchBoxTemplate`'s `Instructions`, `MinimalScrollBar`'s `Event`).
- **Default answers.** The client answers as an idle level 60 character in Stormwind City: `UnitGUID("player")`, `UnitExists`, `UnitLevel`, no group or instance, `C_Map.GetBestMapForUnit` and a small map tree, a 1920x1080 screen, CVars with their defaults (`SetCVar` keeps a value and fires `CVAR_UPDATE`), `issecretvalue` false, the loaded addons in `C_AddOns`, addon message prefixes and sent messages (`ctx.addonSent()`), the Settings API, item quality colors and class names, `C_EncodingUtil` (Base64, Deflate and Zlib, CBOR, JSON) and Blizzard's Lua helpers (`CallbackRegistryMixin`, `EventRegistry`, pools, `CreateVector2D`, `CreateFont`, `CreateDataProvider`, `PanelTemplates_*`, `SecondsFormatterMixin` and more). At level 9 that character is a state a test fills with [`ctx.character`](addon-tests.md#the-ctx-reference) (gear, bags, auras, quests, spellbook, group, target, money, reputation, mail, guild, cooldowns), and the functions that read it answer from it. A mock always wins over a default. Docs: [contracts.md](contracts.md#fake-client-at-offline-level-8-2026-12-05) lists each chosen value.
- **Widgets that answer their types.** A widget method the fake client does not model answers the type Blizzard documents for it (`GetFrameLevel()` a number, `SetTexture()` true, `IsMouseOver()` false), `getmetatable(frame).__index` is the widget type's method table shared by every frame of the type, a key that is no method reads `nil`, `GetChildren` and `GetRegions` list what was made with the frame as parent, and a protected frame anchors to any frame out of combat.

- **Real client API surfaces, widgets, and measured game data.** Only functions, enums, tables, and named frames that exist on the target client are defined (for example, `GetItemInfo` is `nil` on Forever, which uses `C_Item.GetItemInfo`). Standard Lua aliases, Blizzard helpers, dialogs, chat, state drivers, and scanning tooltips work as documented in [What the fake client models](addon-tests.md#what-the-fake-client-models).
- **Item data, characters, and per-character saved variables.** `uncachedItems: [6948]` starts those items with no cached data (`GetItemInfo` queues `GET_ITEM_INFO_RECEIVED`, and `C_Item.RequestLoadItemDataByID` queues `ITEM_DATA_LOAD_RESULT`, delivered in the same frame before the clock moves on the next `wait` or `ctx.advance`). `character: { name: Main, realm: Far Away }` sets who logs in (default `Tester` on `Realm`). `perCharacter` gives other characters' `SavedVariablesPerCharacter` values keyed `Name-Realm`; a hook's `ctx.reload({ character = { name = "Alt" } })` switches characters while carrying account saved variables over:

  ```yaml
  offline:
    toc: MyAddon/MyAddon_Vanilla.toc
    level: 9
    uncachedItems: [6948]
    savedVariables: { MyAddonDB: { shared: 1 }, MyAddonCharDB: { who: main } }
    perCharacter: { Alt-Realm: { MyAddonCharDB: { who: alt } } }
    hooks: MyAddon/tests/offline_hooks.lua
    steps: [ { hook: switch_character } ]
  ```

- **Load order, `savedVariables`, `reload`, and `groups`.** Files load before `savedVariables` and login events (`ADDON_LOADED`, `VARIABLES_LOADED`, `PLAYER_LOGIN`, `PLAYER_ENTERING_WORLD`, `SPELLS_CHANGED`). Use `{ reload: true }` to test persistence across a reload, or replace `steps` with `groups` to give each test case its own fresh load, `savedVariables`, and mock overrides:

  ```yaml
  offline:
    toc: MyAddon/MyAddon_Vanilla.toc
    level: 9
    mocks: { GetMoney: { returns: [0] } }
    groups:
    - label: Rich
      mocks: { GetMoney: { returns: [100000] } }
      savedVariables: { MyAddonDB: { warn: true } }
      steps: [ { call: { addon: MyAddon, entry: can_buy }, returns: [true] } ]
    - label: Poor
      steps: [ { call: { addon: MyAddon, entry: can_buy }, returns: [false] } ]
  ```

- **Events, virtual clock, tooltips, mocks, and entry calls.** Fire real client events (`event`), advance `C_Timer` callbacks and `OnUpdate` scripts on a virtual clock (`wait`), check `GameTooltip` lines (`tooltip`), mock game APIs or replay in-game recordings (`mocks`, `recordings`), and call functions registered with `CheckThat.Entry` (`call`, checking `returns` or `throws`).
- **Drift predictions (`predicts`) and spec coverage (`covers`).** Map plan step IDs to offline step IDs (for example `predicts: { my.step: [offline.1, offline.2.1] }`) so `ct drift` can compare offline predictions against real in-game runs ([Drift ledger](harvesting.md#drift-ledger)). If the plan uses `covers:`, pass `--specs <folder>` when your specs are not in the nearest `openspec/specs`.

## Lua hooks

When YAML data steps are not enough—for example to inspect `ctx.ns`, toggle combat, call internal functions directly, change a mock mid-test with `ctx.mock`, or run custom assertions—add a `hooks:` file to `offline:` (path relative to `--addons`). `ct compile` strips `offline:`, so hook files never ship in plan strings.

```yaml
offline:
  toc: MyAddon/MyAddon_Vanilla.toc
  level: 9
  hooks: MyAddon/tests/offline_hooks.lua
  steps:
  - { event: { name: BAG_UPDATE, args: [0] } }
  - label: The bag handler counted the update
    hook: bag_count
    returns: [1]
  - { hook: block_in_combat, throws: "in combat" }
```

```lua
-- MyAddon/tests/offline_hooks.lua
return {
    bag_count = function(ctx)
        return ctx.ns.bagUpdates
    end,
    block_in_combat = function(ctx)
        ctx.combat(true)
        ctx.ns.DoProtectedWork()
    end,
}
```

A `hook` step calls `hooks[name](ctx, ...args)` and supports `args`, `returns`, and `throws` just like `call`. Hooks run with Lua's full standard library, while addon handlers triggered by `ctx.fire`, `ctx.slash`, or `ctx.advance` still run in the restricted WoW sandbox. Nil reads inside your hook file are excluded from the addon's nil-read report.

See [The `ctx` reference](addon-tests.md#the-ctx-reference) for every field and helper on `ctx` (a plan hook can use every field except `ctx.run`). To write standalone Lua unit tests outside a plan using the same `ctx`, use `ct test` ([Test your addon's Lua](addon-tests.md)).

## Record your own calls

When your addon calls a WoW API that is not in the bundled recordings, capture real answers in game using **CTProbe** (a helper addon bundled with the CheckThat tools; not distributed on CurseForge or Wago).

Run these steps from your addon repository (or the parent folder passed to `--addons`):

1. **Install CTProbe.** Copy the `CTProbe` folder into your client's `Interface/AddOns/` folder and log in. Find `CTProbe` inside your CheckThat install:
   - **Toolkit zip:** `<skills-dir>/ct-test-plan/ct/tools/ctprobe/CTProbe`
   - **Claude Code plugin:** `~/.claude/plugins/cache/checkthat/checkthat/<version>/skills/plan/ct/tools/ctprobe/CTProbe`
   - **CheckThat checkout:** `tools/ctprobe/CTProbe`
2. **Record calls in game.** Type `/ctp record C_Item.GetItemNameByID(6948)` (one command per call). Chat confirms each recorded call.
3. **Save.** Type `/reload` and log out so WoW writes `CTProbe.lua`.
4. **Export to JSON.**

   ```sh
   ct recordings --src "<game folder>/_classic_era_/WTF/Account/<account>/SavedVariables/CTProbe.lua" -o MyAddon/recordings --merge
   ```

   `ct recordings` detects the client from the recorded build and writes `MyAddon/recordings/era.json` or `forever.json`. `--merge` preserves previously recorded calls. Check any `left out` lines in the output.
5. **Reference in your plan or tests.** Set `recordings: MyAddon/recordings` in your `offline:` block (or pass `--recordings MyAddon/recordings` to `ct test`), and mock with `{ recording: "C_Item.GetItemNameByID(6948)" }`.

For plans targeting both clients, record and export once on Era and once on Forever.

- **Allowed calls:** The function's final name must start with `Get`, `Is`, `Has`, `Can`, `Num`, or `Unit` (excluding `GetQuestReward`). Arguments may be numbers, `true`, `false`, `nil`, quoted strings, or bare words. Nothing executes as arbitrary code.
- **Excluded automatically:** Calls that raised errors, calls with a `nil` argument, calls on `player` or player party members, and personal values (character name, realm, GUID, money outside window scenes). Target an NPC instead of a player. Item links have character level, specialization, and unique ID stripped.
- **Before sharing recordings:** Avoid personal names in arguments and review the exported JSON.

**Game data (level 8 and 9).** CTProbe's `/ctp harvest maps` and `/ctp harvest spells <first> <last>` read the map tree and spell names and icons, and `ct recordings` writes them as `<client>-maps.json` and `<client>-spells.json` beside the recorded calls. At level 8 the fake client answers `C_Map.GetMapInfo`, `GetMapChildrenInfo`, `GetWorldPosFromMapPos`, `C_Spell.GetSpellName`, `GetSpellTexture` and `GetSpellInfo` from them: first the bundled files in `tools/recordings`, then your `offline.recordings` folder. Without them it knows a small map tree around Stormwind City and no spell ([tools/ctprobe/README.md](../tools/ctprobe/README.md)).

For details on bundled recordings and contributing calls back to CheckThat, see [Maintain CheckThat](maintaining.md#bundled-recordings) and [Contribute a call the bundled recordings lack](maintaining.md#contribute-a-call-the-bundled-recordings-lack).

## Offline block reference

Detailed rules and fake-client limits for `offline:` blocks at the current level (8):

- **Group step IDs and labels.** Without `groups`, `ct offline` names step N `offline.N`. With `groups`, step N of group G is named `offline.G.N` and labeled `<group label>: <step label>`. Use these exact IDs in `offline.predicts`. Each group starts from a fresh load with its own `savedVariables` (falling back to the block's), its own mock overrides, and zeroed mock call counts.
- **Load order and saved variables.** `## SavedVariables` and `## SavedVariablesPerCharacter` are `nil` while your `.lua` files run (unless `## LoadSavedVariablesFirst: 1` is set), then populated from `savedVariables` before `ADDON_LOADED`, `VARIABLES_LOADED`, `PLAYER_LOGIN`, `PLAYER_ENTERING_WORLD` (`true, false`), and `SPELLS_CHANGED` fire. `IsLoggedIn()` is `false` until `PLAYER_LOGIN`. Register `CheckThat.Entry` callbacks at `PLAYER_LOGIN` (or add `## OptionalDeps: CheckThat` in your TOC). Naming a saved variable not declared in the TOC fails the load step. Because JSON object keys are strings, test numeric table keys across a `reload` step.
- **Reload behavior and gotchas.** `{ reload: true }` fires `PLAYER_LEAVING_WORLD`, `ADDONS_UNLOADING` (`false`), and `PLAYER_LOGOUT`, serializes saved variables (keeping strings, numbers, booleans, and tables without functions or metatables), wipes addon globals/frames/entries, and reloads your addon fresh with `PLAYER_ENTERING_WORLD` (`false, true`). Mocks are re-installed and keep their call counts.
  - Shared table references come back as separate tables after a reload.
  - A self-reference (a table referring to itself or an enclosing table) is dropped during reload serialization.
  - Reload runs in the same Lua process: `_G` and the standard library tables (`string`, `table`, `math`, `bit`, `coroutine`) are restored, so changes made elsewhere—such as to a metatable—can still leak across a reload.
- **Events (`RegisterEvent` and `RegisterUnitEvent`).** `RegisterEvent` and `RegisterUnitEvent` raise if an event does not exist on the target client. `RegisterUnitEvent(event, unit, ...)` delivers the event only when its first argument matches a registered unit—for example, `RegisterUnitEvent(event, "player")` reaches your addon only when the first argument is `"player"`. An `event` step fails the load step before any file runs if the client lacks the event or if `args` has too few or too many values for a documented event (for example `{ event: { name: BAG_UPDATE, args: [0] } }`).
- **Virtual clock (`wait`).** `GetTime()` starts at `1` and `time()` at `1764028800`; `time({ year = ... })` converts a date table. `{ wait: <seconds> }` advances both clocks and runs due `C_Timer.After`, `NewTimer`, and `NewTicker` callbacks in due-time order (then creation order). Timers created during a `wait` run in that same `wait` if they come due. `NewTimer` and `NewTicker` return a handle with `Cancel()` and `IsCancelled()`. A callback that raises fails the `wait` step, and more than 100,000 callbacks in one `wait` also fail the step (catching runaway 0-second timers). The clock carries forward across `reload` (while pending timers are cleared) and resets to `1` in each `group`. At level 7 the clock moves in frames of 1/32 second and runs visible `OnUpdate` scripts ([What the fake client models](addon-tests.md#what-the-fake-client-models)); below level 7, `OnUpdate` scripts do not run. At level 9 a timer made while a frame's timers run (also `C_Timer.After(0, fn)` inside a callback) runs from the next frame on, as the game does.
- **Mocks and the allow list.** From `level: 5`, you can mock any function on the target client's surface except core Lua functions (`loadstring`, `pcall`, `string.format`, `strsub`, and similar) and the fake client's frame, taint, combat, error, and timer primitives (`CreateFrame`, `hooksecurefunc`, `issecurevariable`, `InCombatLockdown`, `C_Timer.*`, and others). Below `level: 5`, only a closed built-in list of item, money, unit, vendor, trainer, and auction APIs can be mocked. Mocking a disallowed function fails the load step with `"mock <name> is not on the allow list"`, and a plan cannot extend the allow list. Mocking a function the target client lacks also fails the load step. Set `mockAfterLoad: true` to install mocks after files load (preserving file-scope `local f = f` captures). Table arguments match by value, and table returns are copied per call. Use `{ recording: "<call>" }` (not combined with `args` or `returns`) to replay recorded game answers. A group gives its own mocks to a fresh load; to change a mock's answers between the steps of one load, call `ctx.mock` in a hook step.
- **Tooltip lines and hooks (`tooltip`).** `GameTooltip` tracks lines added with `AddLine`, `AddDoubleLine`, `SetText`, `ClearLines`, `NumLines`, and `SetOwner`. Check them with `{ tooltip: { lines: 3 } }`, `{ tooltip: { contains: "Sell price" } }`, or `{ tooltip: { line: 2, equals: "Title" } }` (matching left or right text on double lines). On Era, `GameTooltip:HookScript("OnTooltipSetItem", fn)` runs when `SetHyperlink` or `SetItemByID` sets an item; on Forever, registering `OnTooltipSetItem` raises and `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)` runs `fn(tooltip, data)` instead.
- **Global taint limits.** Replacing a game global marks it insecure to `issecurevariable` permanently—even if you restore the original value later. Use `hooksecurefunc` to hook without tainting. Mocking a game global also taints it. Limits: globals are checked after every step and when `issecurevariable` is called, so replacing and restoring a global within a single step with no check in between goes unseen. Table fields remain secure, and protected calls do not raise `ADDON_ACTION_BLOCKED` offline; verify those in game.
- **Script budget, hidden globals, Lua 5.1 scan, and TOC loading.** Event handlers and timer callbacks run under an instruction budget (1 per instruction, 20 per call, failing above 100,000,000 with `"script ran too long"`). `call:` steps, the load step, and slash handlers have no script budget. While addon code runs, `io`, `os`, `jit`, `ffi`, `require`, `package`, `loadfile`, and `dofile` are `nil`, and from level 5 so is `debug` (neither client's census has it). Before loading, CheckThat scans every file the TOC loads (including XML and libraries) for LuaJIT-only syntax that WoW's Lua 5.1 rejects (`goto`, `::label::`, `LL`/`ULL`/`i` suffixes, hex floats, binary literals, numeric underscores, nested `[[ ]]`), which fails the load step. String escapes that Lua 5.1 reads as the plain letter (`\x`, `\z`, `\u{}`, and unknown ones such as `"Interface\Icons"`) are warnings: the game loads the file, so CheckThat loads it with the same string the game makes (the backslash dropped) and prints `warning: <file>:<line>: Lua 5.1 reads \M as the letter M ...`. Write `\\` where you meant a backslash. CheckThat loads `.lua` files and follows `.xml` `<Script>` and `<Include>` entries in order (skipping comments). From level 8 it also builds the XML's frames and templates and runs inline `<Script>` bodies and handlers; below level 8 they do not execute.
- **How a `hooks:` file fails.** A missing file, a file that fails to load or raises when run, a file that does not return a table of functions, a `hook:` step whose name is missing from that table, or a `hook:` step without `offline.hooks` all fail the load step before any addon file runs. The hooks file executes only after the other load checks pass.
- **Nil-read report and `--build`.** CheckThat lists every global read as `nil` by your addon's own files (excluding `Libs/`, `Libraries/`, and your `hooks:` file). This report is advisory and never fails a run. When local census manifests (`tests/manifests/*.json`) match the interface, `ct offline` splits nil reads into present in that build's census, set by addon code, and absent from it. When several builds share an interface, names stay unclassified until you pass `--build <build>` (run with `--client era` or `--client forever` rather than `--client both`, because `--build` names one build).

## Answered-nothing report

Most client functions exist offline but answer nothing until you mock or record them. After each run, `ct test` and `ct offline` list the ones your addon (or a library it ships) called, most called first, with the first call's arguments:

```text
forever: answered nothing: 2 game function(s) the fake client has no answer for. Mock them, or record them in game (ct recordings --suggest):
  GetCVar                                               2x  first: GetCVar("minimapZoom")
  C_Map.GetMapInfo                                      1x  first: C_Map.GetMapInfo(1415)
```

The report is advisory and never changes the result. Calls from your test or hooks file are left out, and a mocked function is not listed.

To turn the list into CTProbe commands, run:

```sh
ct recordings --suggest MyAddon            # add --tests DIR or --client era|forever as for ct test
```

It runs your ct tests and prints one `/ctp record <call>` line per call that CTProbe can record ([Record your own calls](#record-your-own-calls)), and a `left out` line with the reason for each other call (for example, a call that reads your own character, which you mock instead). It writes no file.

## Run Blizzard's own UI Lua (optional)

At level 9 the fake client can run Blizzard's own utility Lua (math, table, colour, aura, item and pool helpers) in place of a stub or a hand-written port. Point it at a local copy of the UI source for each client. Each variable names a folder that holds `Interface/AddOns/Blizzard_*`: a source checkout for that client's branch, or the client's own exported interface files. Put them in `.ct.env` ([Local paths](harvesting.md#local-paths)):

```
CT_UI_SOURCE_ERA=/path/to/classic-era-ui-source
CT_UI_SOURCE_FOREVER=/path/to/forever-ui-source
```

- **Nothing is shipped.** CheckThat does not include or copy the source. Without the variables the fake client answers as before, and `make test` ignores them.
- **What runs.** The utility addons (`Blizzard_SharedXMLBase`, `Blizzard_SharedXML`, `Blizzard_FrameXMLBase`, `Blizzard_FrameXMLUtil`, `Blizzard_Colors` and a few more) run in a sandbox that reads through to the fake client. No panel is built. A frame a file makes while it loads is the fake client's own. A file that fails on something the fake client lacks is skipped, and its names keep the older answer. The widget files (scroll bars, scroll boxes, help tips, tooltips) install too: the fake client reads the source's intrinsic frame types (`EventFrame`, `EventButton`) and fires a child's OnLoad before its parent's, so their mixins find the frames they expect.
- **What it replaces.** A name the census lists whose answer is still a stub, or a hand-written port, takes Blizzard's definition. A table keeps its identity and takes the real members the census names. `ct coverage` and `tools/coverage.py` count them as modeled ("Blizzard UI Lua").
- **Check it.** `ct doctor` lists each variable it finds. `python3 tools/coverage.py` reads the same variables (and `.ct.env`) and shows the change in the report.

## Older offline levels

New plans always use `level: 9`. Older plans keep their declared `offline.level` so stricter fake-client checks do not break existing tests:

| Level | What it adds |
| --- | --- |
| 1 (default when omitted) | Baseline fake client (`GetBuildInfo` returns `11507`, `issecurevariable` returns `false` for every name). `ct offline` prints a warning. |
| 2 | Reads `## Interface:` from the TOC for `GetBuildInfo`; `issecurevariable` returns `true` for fake-client globals and `false` for addon globals. |
| 3 | Real TOC load order, `savedVariables`, `reload` steps, and `groups`. |
| 4 | Client event lists with payload validation, plus virtual clock and `wait` steps (`C_Timer`). |
| 5 | Client API and widget surfaces, `tocs` (`--client`), `recordings`, `tooltip` steps and hook paths, Lua `hooks`, script-time budget, and broad API mocking. |
| 6 | Persistent taint tracking for replaced or mocked game globals. |
| 7 | Frames, events, combat, addon metadata, and clocks that answer as the game's do, Blizzard's Lua helpers, and measured game data (values, strings, enums, tables beyond `C_`, named frames). Dialogs (`StaticPopup_Show`), chat output, slash commands, message filters, attributes and state drivers, tooltip text regions, async item data (`uncachedItems`), and character switching (`character`, `perCharacter`). |
| 8 | Dependencies from sibling folders, TOC conditions and variables, XML frames and Blizzard's templates, typed widget methods and one metatable per widget type, and default answers for the character, the place, settings, addons, addon messages, encoding and Blizzard's Lua helpers. |
| 9 (current) | Typed default answers for documented game functions (marked `(typed default)` in the answered-nothing report), an idle character's bags and no skill lines, next-frame timers made in a timer callback, virtual fonts, census child keys as frames, about 1,300 more Blizzard templates, `WorldMapFrame` data providers and pins, curve objects, `ScrollBox` tree views, more of Blizzard's Lua helpers and idle-character answers, and any TOC field from `GetAddOnMetadata`. |
