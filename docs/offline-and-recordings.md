# CheckThat — Offline plan checks and recordings

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

In addition to standalone Lua unit tests ([Test your addon's Lua](addon-tests.md)), a CheckThat plan YAML can include an `offline:` block that loads your addon's TOC files in the fake WoW client, runs scripted checks and Lua hooks, and replays real WoW API calls captured with CTProbe.

All commands below use `ct` ([Set up the tools](setup.md)) and need LuaJIT (except `ct recordings --src`, which needs only Python; `ct recordings --suggest FOLDER` runs `ct test` and needs LuaJIT).

## Check addon code offline

Add a top-level `offline:` block to your plan YAML and run it with `ct offline`:

```sh
ct offline plans/myaddon.yaml --addons . --client both
ct offline plans/myaddon.yaml --addons . --client both -o build/offline.xml
```

- **Where `--addons` points.** Pass `--addons .` when running from the folder that holds your addon folder. By default, `--addons` points to the folder above the CheckThat repository in a git checkout, or to the folder above your current working directory when running from an installed copy. Paths in `toc`, `tocs`, `hooks`, and `recordings` cannot escape `--addons` with `..`. When the TOC a path names is not there, `ct offline` exits 2 with `offline.toc <path> was not found under --addons <folder>` (or `offline.tocs.<client>` with `--client`).
- **Clients and builds.** Declare `tocs: { era: ..., forever: ... }` and pass `--client era`, `--client forever`, or `--client both` (`both` prefixes each case with `era:` or `forever:`). For a shared TOC with multiple interface numbers, the runner uses the first number for the requested client. Without `--client`, `ct offline` runs `offline.toc` once with its original default. Pass `--build <build>` on a single-client run when several local census builds share an interface and you want to split the nil-read report by build.
- **Output and exit codes.** `ct offline` prints JUnit XML (or writes it to `-o`), prints the nil-read report, Lua 5.1 warnings and the [answered-nothing report](#answered-nothing-report), and exits `0` on pass, `1` on a failed step, or `2` when the plan has no `offline:` block or cannot start.
- **Compiled plans.** `ct compile` strips the `offline:` block completely, so WoW never receives it and editing it does not change the plan digest.
- **Trust.** `ct offline` runs your addon's Lua with your user permissions. Only run it on addons and plans you trust.

```yaml
offline:
  toc: MyAddon/MyAddon_Vanilla.toc
  level: 11   # or level: 9 without Blizzard UI code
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

Declare `level: 11` on new offline blocks. It is level 9 with Blizzard's own UI code on every load (level 10) and a server that replies later ([Level 11](addon-tests.md#level-11)). [Set the code up once](#run-blizzards-own-ui-lua-optional) with `ct setup --ui-source`. When the code is missing, changed or for another client, the run stops and shows that command. It never uses the packaged copies in its place. Declare `level: 9` to run without the code. When your addon then uses a function or window that is proven to act differently, the report lists it under `not checked: needs level 10`, with the difference. The results and the confidence level do not change. [What level 9 cannot test](level-9-gaps.md) has the full list.

At `level: 9`, an offline block can use everything level 8 gives (below), and:

- **Level 9 answers.** Unmodeled documented game functions return typed defaults (`0`, `false`, `""`, or `nil`). The answered-nothing report marks each call `(typed default)`: mock or record the call when a step depends on its answer. Level 9 also adds character and `C_*` state models (`ctx.character`, `ctx.state`), a 16-slot backpack with no skill lines, next-frame nested timers, virtual `<Font>` objects, census child frames, about 1,300 more Blizzard templates (with warnings for unknown templates), `WorldMapFrame` data providers and pins, `C_CurveUtil`, `ScrollBox` tree views, `BackdropTemplateMixin`, `MenuUtil`, `AnchorUtil`, `SpellMixin`, `GameTooltip:IsOwned`, `ScrollingMessageFrame` font methods, case-insensitive `GetAddOnMetadata`, and additional Blizzard helpers. See [contracts.md](contracts.md#fake-client-at-offline-level-9-2026-12-05).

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

<a id="record-your-own-calls"></a>

## Record what your addon needs

When the fake client does not model a WoW API your addon calls, capture real answers with **CTProbe**. CTProbe is a helper addon bundled with the CheckThat tools. It is not on CurseForge or Wago.

Keep the exported recordings inside your own addon repository (for example `MyAddon/recordings`) and commit them with your addon. Follow this loop from your addon repository (or the parent folder passed to `--addons`).

<a id="answered-nothing-report"></a>

### 1. Run `ct test` and read the answered-nothing report

Run `ct test` (offline level 11 by default) or `ct offline`. Most client functions exist offline, but they return nothing or a typed default until you mock or record them. After each run, CheckThat lists the functions your addon or its libraries called. It orders them by call count and shows the first call's arguments:

```text
forever: answered nothing: 2 game function(s) the fake client has no answer for. Mock them, or record them in game (ct recordings --suggest):
  C_Item.GetItemNameByID                                2x  first: C_Item.GetItemNameByID(6948)  (typed default)
  C_Map.GetMapInfo                                      1x  first: C_Map.GetMapInfo(1415)
```

The report is advisory and never changes the test result. CheckThat leaves out calls from your test or hooks file. It also omits mocked functions.

At level 9, documented game functions return a typed default (`0`, `false`, `""`, or `nil`). The report marks them `(typed default)`. Keep a typed default when your test does not depend on the value, such as a guard check. When your code branches on or displays the value, mock or record the call.

### 2. Ask `ct recordings --suggest` what to record

Turn the answered-nothing list into CTProbe commands:

```sh
ct recordings --suggest MyAddon            # add --tests DIR or --client era|forever as for ct test
```

This command runs your `ct test` suite and writes no files. It prints one `/ctp record <call>` line for each call CTProbe can record. It also prints a `left out` line with the reason for each other call. The same filter applies to `ct capture-drift`. It skips widget methods, actions, queries about the player or pet, and arguments CTProbe cannot read. A missing argument list cannot establish a zero-argument call. Use mocks for skipped calls.

### 3. Install CTProbe

Use the [author recorder](../tools/ctprobe/README.md) for this task. Copy **only CTProbe** into `Interface/AddOns/`. If a research copy is already installed, move that addon folder aside first. Keep `WTF` and the saved evidence. The recorder waits for a command and needs no companions.

- **Toolkit zip:** `<skills-dir>/ct-test-plan/ct/tools/ctprobe/CTProbe`
- **Claude Code plugin:** `~/.claude/plugins/cache/checkthat/checkthat/<version>/skills/plan/ct/tools/ctprobe/CTProbe`
- **CheckThat checkout:** run `make build-toolkit` and use `build/toolkit/ct-test-plan/ct/tools/ctprobe/CTProbe`.

### 4. Record in game and `/reload`

Type each `/ctp record <call>` command in WoW chat, one command per call:

```text
/ctp record C_Item.GetItemNameByID(6948)
```

Chat confirms each recorded call. Then type `/reload`. WoW writes `SavedVariables/CTProbe.lua` on `/reload`, so you do not need to log out.

For plans or tests that target both clients, record and export once on Era and once on Forever.

### 5. Export with `ct recordings`

Run `ct recordings` against the saved file for each client you recorded on:

```sh
# Classic Era
ct recordings --src "<game folder>/_classic_era_/WTF/Account/<account>/SavedVariables/CTProbe.lua" -o MyAddon/recordings --merge

# WoW Forever
ct recordings --src "<game folder>/_forever_/WTF/Account/<account>/SavedVariables/CTProbe.lua" -o MyAddon/recordings --merge
```

`ct recordings` detects the client from the recorded build and writes `MyAddon/recordings/era.json` or `MyAddon/recordings/forever.json`. `--merge` keeps previously recorded calls. Check any `left out` lines in the output. Commit `MyAddon/recordings/` with your addon.

### 6. Use the recording in a plan or test

Point your plan or test run at your own recordings folder:

- In a plan's `offline:` block, set `recordings: MyAddon/recordings`.
- With `ct test`, pass `--recordings MyAddon/recordings`.

CheckThat also ships bundled recordings, and your own folder wins for the same label or ID.

Setting `recordings:` or `--recordings` alone does not make recorded function calls answer. A recorded function call answers only where a plan or test mocks it by name:

- **In a plan's `mocks:`:** `{ recording: "C_Item.GetItemNameByID(6948)" }`
- **In `ct test` options:** `mocks = { ["C_Item.GetItemNameByID"] = { recording = "C_Item.GetItemNameByID(6948)" } }`
- **Inside a `ct test` or hook:** `ctx.mock("C_Item.GetItemNameByID", { recording = "C_Item.GetItemNameByID(6948)" })`

### 7. Record other arguments or game situations (scenes)

To record other arguments for the same call, run `/ctp record` again, `/reload`, and export with `--merge`.

Vendor, trainer, and auction calls return nothing unless that game window is open. Run `/ctp record`, then `/ctp record arm` (or `/ctp record arm <scenes>`). Open and close each window, check `/ctp record status`, and `/reload`. CTProbe adds scene prefixes such as `gear:` or `class:` (for example `gear:GetMerchantItemInfo(1)`) so different windows stay separate. See [Recording window scenes in game](maintaining.md#recording-window-scenes-in-game) for the full list of scenes.

### 8. Harvest static game data

**Maintainers only.** The following commands require the full research probe in a source checkout. Authors can use the bundled data or import a previous harvest without installing the research probe.

Unlike `/ctp record` calls, harvested static game data answers automatically when you set `offline.recordings` or pass `--recordings`. Run `ct recordings -o MyAddon/recordings --merge` after a harvest. It writes `<client>-<kind>.json` into your folder for each harvest you ran in game:

- **Level 8 and up:**
  - `/ctp harvest maps` (`<client>-maps.json`): answers `C_Map.GetMapInfo`, `GetMapChildrenInfo`, `GetWorldPosFromMapPos`, `GetMapWorldSize`, and `GetMapRectOnMap`. At level 9, it also answers `C_Map.GetMapGroupID` and `GetMapGroupMembersInfo`. Without it, the fake client knows only a small map tree around Stormwind City.
  - `/ctp harvest spells <first> <last>` (`<client>-spells.json`): answers `GetSpellInfo`, `GetSpellTexture`, `C_Spell.GetSpellInfo`, `GetSpellName`, `GetSpellTexture`, and `DoesSpellExist`. Without it, the fake client knows no spells.
- **Level 9 and up (including levels 10 and 11):**
  - `/ctp harvest items <first> <last>` (`<client>-items.json`): feeds `GetItemInfo`, `GetItemFamily`, `GetItemSpell`, `IsUsableItem`, `GetItemSetInfo`, `GetItemStats`, `GetItemInfoInstant`, `IsItemKeystoneByID`, and their `C_Item.*` forms. Revision 2 of the item file adds optional `maxStack` from the eighth return of `GetItemInfo`, plus `minLevel`, `sellPrice`, `expansionID`, `setID`, `isCraftingReagent` and `itemDescription`. Older files still load. The probe reads these fields from the existing call.
  - `/ctp harvest atlases` (`<client>-atlases.json`): answers `C_Texture.GetAtlasInfo`, `GetAtlasInfo`, `CreateAtlasMarkupWithAtlasSize`, and `Texture:SetAtlas`/`GetAtlas`.
  - `/ctp harvest spellflags <first> <last>` (`<client>-spellflags.json`): answers passive, harmful, helpful, range, auto-repeat, important, usable, subtext, description, base cooldown, power cost, and max-stack spell queries plus `GetSchoolString`.
  - `/ctp harvest traits` (`<client>-traits.json`): answers Era named talent tabs (`GetTalentInfo` and related calls) and Forever spec trees (`C_ClassTalents.GetTraitTreeForSpec`, `C_Traits.*`, and `GetSpecializationInfoForClassID`).
  - `/ctp harvest itemclasses` (`<client>-itemclasses.json`): answers `GetItemClassInfo`, `GetItemSubClassInfo`, and their `C_Item.*` forms.
  - `/ctp harvest widgets` (`<client>-widgets.json`): feeds recorded default return values for widget methods.

Plain `GetItemInfo` and `C_Item.GetItemInfo` call recordings in your `<client>.json` do not seed the item model automatically. To seed items from your folder, run `/ctp harvest items`. Otherwise, mock the call in your own test or plan with a recording or a value:

```lua
ctx.mock("C_Item.GetItemInfo", { recording = "C_Item.GetItemInfo(6948)" })
ctx.mock("C_Item.GetItemInfo", { args = { 6948 }, returns = { "Hearthstone" } })
```

In a plan's `mocks:` block, write `{ recording: "C_Item.GetItemInfo(6948)" }` or `{ args: [6948], returns: [Hearthstone] }`.

See [`tools/ctprobe/README.md`](https://github.com/NullStatBonus/wow-checkthat/blob/main/tools/ctprobe/README.md) for harvest ranges and status commands.

### 9. Review before committing

- **Allowed calls:** The function's final name must start with `Get`, `Is`, `Has`, `Can`, `Num`, or `Unit` (excluding `GetQuestReward`). Arguments may be numbers, `true`, `false`, `nil`, quoted strings, or bare words. Nothing executes as arbitrary code.
- **Excluded automatically:** CTProbe drops calls that raised errors, calls with a `nil` argument, and calls on `player` or party members. It also strips personal values (character name, realm, GUID, money outside window scenes). Target an NPC instead of a player. Item links drop character level, specialization, and unique ID.
- **Before committing:** Avoid personal names in arguments. Review the exported JSON before you commit `MyAddon/recordings/` with your addon.

## Offline block reference

Detailed rules and fake-client limits for `offline:` blocks at level 9 and up (current level is 11):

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
- **Global taint limits.** Replacing a game global marks it insecure to `issecurevariable` permanently—even if you restore the original value later. Use `hooksecurefunc` to hook without tainting. Mocking a game global also taints it. Limits: globals are checked after every step and when `issecurevariable` is called, so replacing and restoring a global within a single step with no check in between goes unseen. At level 9 and up, protected frame calls in combat are blocked and fire `ADDON_ACTION_BLOCKED`; at level 10 and up, Blizzard code reading a tainted global also cannot change protected frames in combat. Verify full restricted-environment taint in game.
- **Script budget, hidden globals, Lua 5.1 scan, and TOC loading.** Event handlers, timer callbacks, `ctx.slash`, and `ctx.entry` run under a script budget of 100,000,000 units (`"script ran too long"`). In `ct offline`, each call counts 20 units after the first 2 million instructions; in `ct test` at level 9 and up, only Lua instructions count. YAML `call:` steps and the load step have no script budget. While addon code runs, `io`, `os`, `jit`, `ffi`, `require`, `package`, `loadfile`, and `dofile` are `nil`, and from level 5 so is `debug` (neither client's census has it). Before loading, CheckThat scans every file the TOC loads (including XML and libraries) for LuaJIT-only syntax that WoW's Lua 5.1 rejects (`goto`, `::label::`, `LL`/`ULL`/`i` suffixes, hex fractions, signed hex exponents, bit operators, binary literals, numeric underscores, nested `[[ ]]`), which fails the load step. Both clients accept integer hex literals with an unsigned exponent such as `0x1p4`. Level 9 applies the same scan to `loadstring` text. String escapes that Lua 5.1 reads as the plain letter (`\x`, `\z`, `\u{}`, and unknown ones such as `"Interface\Icons"`) are warnings: the game loads the file, so CheckThat loads it with the same string the game makes (the backslash dropped) and prints `warning: <file>:<line>: Lua 5.1 reads \M as the letter M ...`. Write `\\` where you meant a backslash. CheckThat loads `.lua` files and follows `.xml` `<Script>` and `<Include>` entries in order (skipping comments). From level 8 it also builds the XML's frames and templates and runs inline `<Script>` bodies and handlers; below level 8 they do not execute.
- **How a `hooks:` file fails.** A missing file, a file that fails to load or raises when run, a file that does not return a table of functions, a `hook:` step whose name is missing from that table, or a `hook:` step without `offline.hooks` all fail the load step before any addon file runs. The hooks file executes only after the other load checks pass.
- **Nil-read report and `--build`.** CheckThat lists every global read as `nil` by your addon's own files (excluding `Libs/`, `Libraries/`, and your `hooks:` file). This report is advisory and never fails a run. When local census manifests (`tests/manifests/*.json`) match the interface, `ct offline` splits nil reads into present in that build's census, set by addon code, and absent from it. When several builds share an interface, names stay unclassified until you pass `--build <build>` (run with `--client era` or `--client forever` rather than `--client both`, because `--build` names one build).

<a id="run-blizzards-own-ui-lua-optional"></a>

## Run Blizzard's own UI Lua

Offline levels 10 and 11 (the default for `ct test`) **require** Blizzard's UI code and find the copy from `ct setup --ui-source` automatically. Passing `--ui-source` explicitly (on `ct test`, `ct offline`, `ct check-plan`, or `ct verify-addon`) validates explicit `CT_UI_SOURCE_ERA` / `CT_UI_SOURCE_FOREVER` pins and does not fall back to the default cache. At level 9, the fake client loads Blizzard's utility Lua (math, table, color, aura, item, and pool helpers) optionally in place of stubs or hand-written ports when you point it at a local copy for each client. Each variable names a folder holding `Interface/AddOns/Blizzard_*`: a source checkout for that client's branch, or the client's exported interface files. Add them to `.ct.env` ([Local paths](harvesting.md#local-paths)):

```
CT_UI_SOURCE_ERA=/path/to/classic-era-ui-source
CT_UI_SOURCE_FOREVER=/path/to/forever-ui-source
```

- **Nothing is shipped.** CheckThat never copies or ships Blizzard source files. Without these variables, the fake client runs as before, and `make test` ignores them.
- **What runs.** Utility addons (`Blizzard_SharedXMLBase`, `Blizzard_SharedXML`, `Blizzard_FrameXMLBase`, `Blizzard_FrameXMLUtil`, `Blizzard_Colors`, and others) run in a sandbox backed by the fake client. No panel is built. Files that fail on missing engine behavior are skipped, keeping the older answer. Widget files (scroll bars, scroll boxes, help tips, tooltips) install too: the fake client reads source intrinsic types (`EventFrame`, `EventButton`) and runs child `OnLoad` handlers before parent `OnLoad` handlers.
- **What it replaces.** Blizzard definitions replace census stubs and hand-written ports. Census tables keep their identity and gain real members. `tools/coverage.py` counts installed names as modeled (`"Blizzard UI Lua"`).

**Get the code.** Run `ct setup --ui-source` once for each game version, or `ct setup --ui-source era` for one client. It needs Git, LuaJIT and network access, and downloads about 50 MB for each client. The copy goes to `~/.cache/checkthat/ui` (`%LOCALAPPDATA%\checkthat\ui` on Windows), in a folder named by the client and the pinned commit, so a toolkit upgrade keeps it. Set `CT_UI_CACHE` to use another folder. Later runs verify the copy without the network. Two runs at once share one download, and a stopped download leaves no half copy. After a toolkit upgrade with a new game version, run it again and replace the lines you saved. Levels 10 and 11 find the cached copy automatically. For level 9 or explicit `--ui-source` verification runs, set the printed `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER` variables ([the verification example](verification.md#use-blizzard-ui-code)).

For one client, run `python3 tools/ui_source.py --prepare era --helper Accumulate --helper GetTime` from the tools root. Use `--prepare forever` for Forever. This works in the installed skill bundle with Git and LuaJIT. It checks the configured client folder first. The environment takes precedence over `CT_ENV`, the current directory’s `.ct.env` and `~/.checkthat.env`, in that order. From an addon folder use the full path to `tools/ui_source.py`. Preparation verifies that checkout and reports available level 9 providers for the requested names. Correct a missing or mismatched configured folder before continuing. An unset or empty client path selects the copy from `ct setup --ui-source` and downloads it when it is missing. A source checkout uses its `build/wus-*` folders first when they exist. An unclassified name has no matching inventory entry. A successful probe cannot show which code the addon exercised.

For the Era macro editor, run `python3 tools/ui_source.py --prepare era --helper MacroFrame_SaveMacro`. The first result describes the empty startup function. The second confirms that loading Blizzard_MacroUI replaces it and that saving edited text calls EditMacro once. The probe intercepts that call. It does not verify persistence or execute a macro.

Set the printed variable for subsequent commands. After the corresponding check succeeds, add the printed line to `~/.checkthat.env`. For one POSIX shell, use `export CT_UI_SOURCE_ERA="PATH"` or `export CT_UI_SOURCE_FOREVER="PATH"` with the printed path in quotes. If a checkout fails verification, delete the folder or move it aside and retry. If loading fails, report the error. Set the affected variable to an empty string to run packaged checks.

From a development checkout with Git, LuaJIT and the project Python environment, run `make ui-source`.
The first run downloads the pinned Classic Era and Forever UI files. Later runs reuse clean copies.
The command checks the commit and census build for each client, runs a dialog test on both,
then writes the inventories to `build/coverage-ui/`. For subsequent commands in this shell, run
`export CT_ENV="$PWD/build/ui-source.env"` from the project root. Existing shell variables take priority.
This leaves your settings files unchanged. If you already use a custom `CT_ENV`, copy the two generated
paths into that file instead. Only enable UI code from a trusted source.

**Check the result.** `ct doctor` lists each configured folder. For addon tests, `ct test --ui-source` verifies the selected pins and requires providers on every test load. Use `--client era` or `--client forever` to check one local tree. Level 9 JUnit output includes the minimum number of installed Blizzard Lua names across loads as `uiSourceProviders`, with a client suffix when you select a client. Zero means at least one load fell back to packaged behavior. Check the client path with `tools/ui_source.py --prepare era` or `--prepare forever`. An absent count gives no evidence of source loading. `python3 tools/coverage.py` reads the same variables and reports the coverage change.

For a level 9 plan with both client TOCs, run `ct offline plan.yaml --addons . --ui-source --client both`. Without `--client`, the gate checks the first interface in `offline.toc`. It verifies the chosen local Git checkout against that client’s commit and census build. The JUnit properties include `uiSourcePin` and `uiSourceProviders`, with client suffixes when selected. A missing or wrong checkout, wrong TOC or earlier level exits with code 2. A missing provider count, a zero count or a reported source error adds a failed JUnit case and exits with code 1. Without the flag, the existing fallback behavior stays available.

Use `--ui-helper Accumulate` with `ct offline` or `ct test` to require the named Blizzard provider. Repeat for additional names. The option includes `--ui-source` checks and fails on any missing provider across groups and reloads. Select clients separately if the names differ. A passing check establishes availability. Test the behavior separately.

A positive count alone cannot show which helper ran. Check the provider and its result from your hook. Repeat after reload when the plan tests persistence.

The loader starts Blizzard Lua in the game UI before login events. It does not simulate character selection.
The settings registrar keeps its captured callbacks. A fresh registrar waits for the two startup events.
Player models use the stock camera update when available. Changing race or sex after the UI loads
uses the offline pan calculation because Blizzard caches the original character.

Matching UI source supplies the post-login `SettingsRegistrar.registrants` callbacks on the captured
non-Mac profiles. Loading definitions does not run those callbacks. A test can call them in order
to build the stock settings sections. Missing files or a different registration order leave the
captured slots as stubs.

At level 9 with matching UI source, a trusted test can use `ctx.slash("/randomfavoritepet")` and
`ctx.slash("/dismisspet")` with a populated `petJournal` fixture. The loader resolves reviewed public
handlers after existing providers load. It excludes script evaluation and private commands.
This does not change the commands permitted in imported plans.

On both clients, level 9 keeps `closedInfoFramesAccountWide` separate from `closedInfoFrames`.
With matching Forever source, `AddPerksProgramTutorials()` uses these completion flags to register watchers.
Registration does not imply that the Trading Post is available.

With matching source, set `ctx.state({voice={muted=true,speakForMe=true}})` and fire
`ctx.fire("VOICE_CHAT_MUTED_CHANGED", true)` to test the muted prompt on `ChatFrame3.editBox`.
The runner handles the window event without connecting to a voice service.

On Classic Era with matching source, `PlayerReportFrame` uses the Blizzard dialog methods.
Offline tests can inspect the arguments to `C_ChatInfo.ReportPlayer` with a local spy. No report leaves the simulator.

With matching source, `AsyncRequests:CreateAsyncRequest` uses the existing virtual timers and events.
Use `ctx.fire` to deliver the response and `ctx.advance` to reach the timeout. A stopped request
ignores late events until you start it again.

The loader also reads the client's compatibility files when available. Their own
`loadDeprecationFallbacks` check runs at startup. Existing answers take priority.
A direct legacy alias uses its namespace function and shares its coverage classification.
For example, `GetSpellQueueWindow` uses `C_Spell.GetSpellQueueWindow`.

At level 9, `C_AddOnProfiler.MeasureCall` runs the callback and returns its
measurement followed by all callback results. Use `AddMeasuredCallEvent` on
the same namespace to record a marker in every active measurement. With UI
source enabled, Blizzard’s `BenchmarkUtil.RunBenchmark` uses this path.
Time advances only with the virtual clock (one million ticks per second).
Byte counts sum increases and decreases in the local Lua heap between samples.
They include harness overhead and miss allocations freed between samples.
Use the client to measure actual performance.

To test performance warnings at level 9, supply an engine result with `ctx.character`.

```lua
ctx.character({ player = { profiler = { message = {
    type = Enum.AddOnPerformanceMessageType.SpecificAddOnErrorDialog,
    addOnName = "Example",
    metric = Enum.AddOnProfilerMetric.PeakTime,
    metricValue = 40,
    thresholdValue = 30,
} } } })
ctx.advance(10)
```

These example numbers are synthetic. The offline client returns a copy of the supplied message from
`C_AddOnProfiler.CheckForPerformanceMessage()`. With no message or with `profiler.enabled = false`,
the call returns no values. With Blizzard UI source, polling starts when a message is supplied and
stops when it is cleared. Blizzard's handler skips combat and displays each message type once per UI
session. No live measurements or telemetry are sent.

With UI source enabled, tests can register the stock visibility settings for action bars 2 through 8.
The binding confirmation dialog also uses Blizzard's callbacks. Supply the character binding proxy
when testing that dialog. The loader skips automatic registration of the full settings categories.

With UI source enabled, combat log menus use Blizzard's own Lua and the simulated chat filters.
The loader skips the combat log startup code. If the source lacks the expected menu section,
the loader leaves those functions alone. Menu tests check filter state and callbacks. They do not check rendering.

## Older offline levels

New plans use `level: 11`, or `level: 9` when the computer has no copy of Blizzard's UI code. Older plans keep their declared `offline.level` so stricter fake-client checks do not break existing tests:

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
| 9 | Typed default answers for documented game functions (marked `(typed default)` in the answered-nothing report), an idle character's bags and no skill lines, next-frame timers made in a timer callback, virtual fonts, census child keys as frames, about 1,300 more Blizzard templates, `WorldMapFrame` data providers and pins, curve objects, `ScrollBox` tree views, more of Blizzard's Lua helpers and idle-character answers, and any TOC field from `GetAddOnMetadata`. |
| 10 | Level 9 with Blizzard's own UI code on every load. |
| 11 (current) | Level 10 with a server that replies later. Forever hides who a unit is in a dungeon. |
