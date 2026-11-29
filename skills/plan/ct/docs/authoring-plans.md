# Write a plan

A CheckThat plan is a YAML file that defines the in-game steps a tester runs in WoW, the evidence CheckThat verifies automatically, and an optional `offline:` block for fake-client checks. `ct compile` turns the YAML file into a `!CT1!` string that CheckThat imports in game.

All commands below use `ct` ([Set up the tools](setup.md)).

## Minimal plan

Here is a minimal two-step plan for the `HelloCT` starter addon (`examples/HelloCT/plans/hello.yaml`). It checks the addon version first, tests a live bag update second, and includes an `offline:` block at `level: 7`:

```yaml
ct: 1
kind: plan
addon: HelloCT
title: HelloCT in-game test plan
purpose: feature
preamble: >-
  Play any character on either client, out of combat. Install HelloCT beside
  CheckThat. The first step checks the version; stop there if it fails.
commands:
- /hello
logs:
  facts:
    global: CheckThatDB
    path: global.facts
    format: strings
    cap: 100
requirements:
  loaded:
    text: HelloCT is loaded
    probe: addon-loaded
    name: HelloCT
sections:
- id: s1
  title: Bag updates
  requires:
  - loaded
  steps:
  - id: hello.version
    title: Check the HelloCT version
    action:
      kind: copy-slash
      text: /hello
    expect: Chat shows a line that starts with HelloCT. The card records the result by itself.
    verify:
    - assertions
    auto: true
    timeout: 120
    assertions:
    - kind: fact
      source: facts
      addon: HelloCT
      key: version
      op: ge
      value: 100
      label: HelloCT is 0.1.0 or newer
  - id: hello.bags
    title: Move an item in your bags, then count
    action:
      kind: manual
      text: Open your bags and move any item to another slot. Then click Run.
      commands:
      - /hello
    expect: Chat says "HelloCT:" and a count of 1 or more. The card records the result by itself.
    verify:
    - assertions
    auto: true
    timeout: 180
    assertions:
    - kind: fact
      source: facts
      addon: HelloCT
      key: bags
      op: ge
      value: 1
      label: At least one bag update was counted
offline:
  toc: HelloCT/HelloCT_Vanilla.toc
  level: 7
  tocs:
    era: HelloCT/HelloCT_Vanilla.toc
    forever: HelloCT/HelloCT_Camelot.toc
  steps:
  - label: The count starts at 0
    call: { addon: HelloCT, entry: count }
    returns: [0]
  - label: A bag update reaches the handler
    event: { name: BAG_UPDATE, args: [0] }
  - label: The count is 1
    call: { addon: HelloCT, entry: count }
    returns: [1]
```

## Workflow

Run these steps from the folder that holds your addon folder (for example the parent of `HelloCT/` or your addon repository root):

1. **Draft the plan.** Write a YAML file in `plans/`, ask a coding agent with [Plan skills](skills.md) to interview you and draft it, or convert an existing Markdown checklist to a starting draft:

   ```sh
   ct from-md docs/my-checklist.md --addon MyAddon -o plans/myaddon.yaml
   ```

   Treat a converted Markdown file as a list to trim down, not a final plan (see [Keep a plan short](#keep-a-plan-short)).

2. **Validate the plan.**

   ```sh
   ct validate plans/myaddon.yaml --addon-src MyAddon
   ```

   `ct validate` checks the schema and cross-field rules. It fails on a step that asserts its own result line. It warns when:
   - the first step does not check the addon's version;
   - the plan has more than 25 steps or a section has more than 10 (each `cases` entry counts as a step);
   - player-facing text (`action.text`, `setup`, `expect`) refers to a step by number or id instead of what the player did (add `on purpose` in `notes` if the game itself displays the id);
   - the first step's version check accepts an older build than the TOC's `## Version:` (when `--addon-src` is passed or `offline.toc` exists);
   - a plan that sets `purpose` puts a slash command in `action.text` or `expect`, mentions logs in `expect`, or exceeds 12 steps on a `foundation` plan.

3. **Run offline checks and dry-run the flow.**

   ```sh
   ct lines plans/myaddon.yaml --addon-src MyAddon --strict
   ct offline plans/myaddon.yaml --addons . --client both
   ct replay-flow plans/myaddon.yaml
   ```

   Run `ct offline` only on plans that have an `offline:` block.

4. **Compile the plan.**

   ```sh
   ct compile plans/myaddon.yaml -o build/myaddon.ct
   ```

   `ct compile -o` creates any missing parent folders automatically (such as `build/`). When a plan uses keys added in newer plan revisions (`commands`, `within`, the `money`/`bag-free-slots`/`item-count`/`frame-text` probes, the `bind-location`/`in-combat` probes, `call` on a step that is not `auto`, or `capture`), `ct compile` stamps `needs: <revision>` automatically so an older CheckThat addon refuses the plan cleanly instead of skipping an unknown check. Leave `needs` out of your YAML; `ct validate` rejects a `needs` value that is too low for the plan's keys or higher than your tools understand.

5. **Import and run in WoW.** Copy your addon and `CheckThat` into `Interface/AddOns/` and log in. Type `/ct import`, paste the contents of `build/myaddon.ct`, and select **Start run** (or type `/ct start MyAddon`). To try CheckThat by itself before running your own plan, choose **CheckThat self-test (built-in)** in `/ct import`.

6. **Save and collect results.** After finishing the run, type `/reload` (or log out) so WoW saves the run to disk. Then collect and summarize it:

   ```sh
   ct collect --plan plans/myaddon.yaml --dest evidence
   ct report --dest evidence
   ```

   See [Collect evidence](harvesting.md) for reports, diffs, trends, and screenshots, and [Feature reference](features.md#automatic-steps) for automatic step rules.

## Keep a plan short

Reserve in-game plans for what a fake client cannot prove: real game data and events, UI drawing, sound, combat and protected actions, other addons, and saved variables across `/reload`. Move pure logic to `ct test` ([Test your addon's Lua](addon-tests.md)).

- Give each step a complete player-facing flow, not one isolated detail.
- Keep plans to at most 25 steps and sections to at most 10. Before each release, run your short foundation plan rather than every feature plan.
- Measure coverage instead of guessing: map spec requirements to plan steps and unit tests with `ct coverage` ([Check what the plans cover](#check-what-the-plans-cover)).
- Long plans can roll over your addon's debug log cap mid-run—making late absence or exact-count checks unprovable—and can leak state from earlier steps.

## Lists, async steps, and steps for one character

- **Multiple actions.** `action.text` can be a list of 2 to 6 short actions. The card renders a checkbox for each item so the tester can tick them off. Ticks are saved on the attempt and unticked items appear in reports, though ticks never record a verdict on their own. Keep `copy-slash` text as a single string.
- **Multiple results.** `expect` can be a list of 2 to 6 short expected results, shown as separate lines on the card.
- **Plan version.** Top-level `version` is an author label (such as `"1.2"`) ignored by CheckThat. To verify the loaded addon version in WoW, use a version step checking a `version` fact.
- **Clients.** Set `clients` on a step or section to limit it to one client: `era` or `forever` (or the long forms `classic-era` and `forever-camelot`). `ct compile` writes the long forms automatically.
- **Cleanup.** Set `cleanup` on a step to a short sentence that undoes what the step changed (such as `"Turn the feature back on."`). After the step finishes, the card shows it in amber under the result (`Then: ...`) and at the top of the next step (`First, after the last step: ...`), surviving `/reload`. Use WoW color codes, never Markdown.
- **Checked when the run starts.** Set `async: true` on an `auto` step to evaluate its required checks once when the run starts (or reopens via rerun), against the whole retained log. If it passes, CheckThat records `at: "start"` and skips showing the card. Otherwise the step waits for its normal turn. Use `async: true` only for checks that only the current build can satisfy (such as a `version` fact with `eq` or a state probe), because the retained log can contain lines from earlier sessions. Validation rejects `async: true` with `setup`, `call`, `reload`, or any required check that requires a time window: `absent: true`, a `fact` with `op: missing`, `count.exactly`, or `count.max`.
- **Class or profession steps.** A requirement can specify `class` (tokens such as `MAGE`) or `profession` (localized names) with `unmet: inapplicable`. When another character opens the step, CheckThat marks it inapplicable with the requirement's text and never starts its timer. Without `unmet: inapplicable`, an unmet requirement blocks the step as usual. If WoW cannot report class or professions, the requirement passes.

```yaml
requirements:
  caster:
    text: This step needs a Mage or a Priest.
    class: [MAGE, PRIEST]
    unmet: inapplicable
# in a step:
  requires: [caster]
  action:
    kind: manual
    text:
    - Walk into the dungeon.
    - Wait 10 seconds inside.
    - Walk out again.
  expect:
  - The prompt closes when you enter the dungeon.
  - The prompt appears again outside.
```

`ct replay-flow` feeds an async step's expected lines before the run starts so it passes at start. A replay hooks file can set `unmet = { caster = true }` to exercise the inapplicable branch.

## Foundation and feature plans

Declare why a plan exists with `purpose`. `ct compile` strips `purpose` before sending the plan to WoW.

- **`purpose: foundation`** is your release gate. It answers: *do the core systems everything else depends on work in the real game?*
  - Identify your pillars first—the systems whose failure breaks every feature—and name each by its real-game risk (missing client API, real event never arriving, UI failing to draw, saved data lost across `/reload`).
  - One character runs it: any class, any level, no profession, in one stated location—one run per client. List those assumptions in `preamble`.
  - Move steps needing a specific class, profession, dungeon, fight, or third-party addon into a feature plan, an `offline:` block, or `ct test`. Name what moved and where in `preamble`.
  - Aim for one section per pillar, one or two steps per pillar, and 8 to 12 steps total. At least one step should cross a real game threshold end to end. Avoid steps whose only job is restoring one setting.
- **`purpose: feature`** tests one feature deeply: edge cases, negative cases, both clients, multi-character role sets, combat, or instances. Run it when the feature changes, then retire it or keep it as a regression plan.

Write both kinds in player language: `action.text` states what the player does (keeping commands in `commands` behind **Run**), and `expect` states what appears on screen—never what gets logged.

When a plan sets `purpose`, `ct validate` warns (without failing) about:
- a slash command written inside `action.text` or `expect` (except `copy-slash` text, which is the command itself);
- `"log"`, `"logs"`, `"logged"`, or `"logging"` in `expect` (`"log in"`, `"log out"`, and `"log on"` are allowed);
- a `foundation` plan with more than 12 steps (counting `cases`).

## Plan sets

When a feature plan would exceed 25 steps, split it into a set of plans by area—such as `myaddon.core.yaml`, `myaddon.ui.yaml`, and `myaddon.compat.yaml`—run one after another by the same character.

- Give each plan its own version step, setup step, and final no-Lua-error step (`scope: run` on the quiet `errors` source; see [Unit-test checks](#unit-test-checks)).
- Give each plan its own section and step id ranges so no id appears in two plans.
- Name every partner file in each plan's `preamble`.
- CheckThat stores one active plan per addon and starts runs from the last imported plan. Import, start, and finish one plan before importing the next.

For checks requiring multiple characters (such as bank and alt characters), write one plan per role (`<name>.<role>.yaml`). See [Plan skills](skills.md).

## Test settings

A plan that assumes default settings fails for testers who customized them, and step commands that overwrite settings disrupt the tester's own setup. When a plan depends on specific settings, add a test-settings mode to your addon:

- Provide a toggle command (for example `/my testsettings on` and `off`) that saves the character's real settings and frame positions aside, activates fresh test defaults, and restores the real settings on `off`. Keep the mode active across `/reload` and print a chat notice at login while it is active.
- Before swapping settings, close open dialogs, previews, or pending callbacks, and write one debug log line for the swap rather than one per setting.
- In the plan's setup step, run commands in this order: turn debug logging on, enable `testsettings on`, then `/reload`. Assert the debug-on line, login line, and active test-settings line. Turn debug logging on first so no lines are dropped.
- In the plan's final step (or via `CheckThat.OnRun` in [Make your addon testable](debug-logging.md#react-to-run-start-and-end)), restore the tester's settings and assert the restore line.

Subcommands under your addon's slash prefix require no special configuration—listing `/my` in `commands:` allows `/my testsettings on` and `/my testsettings off`.

## Commands of the addon under test

A plan targets any addon by its folder name (`addon: MyAddon`). Step commands, copy boxes, and macros may use shared commands (`/reload`, `/reloadui`, `/console scriptErrors 0|1`) plus the addon's own slash prefixes listed in `commands:`:

```yaml
addon: MyAddon
commands: [/my, /myaddon]
```

- Each prefix is one word after `/`, up to 8 prefixes. Listing `/my` allows `/my` and any subcommand like `/my debug on`.
- `ct validate` and in-game import always reject `/run`, `/script`, `/dump`, `/console` (except `scriptErrors 0|1`), game debug tools (`/fstack`, `/etrace`, `/tinspect`, `/api`), `/macro`, `/logout`, `/quit`, and `/camp`. Plans for other addons also cannot list or use the slash commands CheckThat reserves for CheckThat, KeepThat, DontDoThat, or ClosestVendor. Any step command whose prefix is not listed fails `ct validate` with `list its prefix in commands`.
- In game, CheckThat offers a listed prefix as a **Run** button or in the `CT` macro only when WoW confirms your addon registered that `SLASH_<NAME>1` global, or when your addon declares its prefixes with `CheckThat.Commands("MyAddon", { "/my", "/myaddon" })` ([Make your addon testable](debug-logging.md#declare-slash-commands)). Commands owned by another addon or by Blizzard are never offered as buttons, though the tester can still type them.
- The start screen lists which commands are offered and which are not, and `/ct log` prints `plan commands offered: ...; not offered: ...`.
- `commands:` requires plan revision 2; `ct compile` writes `needs: 2` automatically.

## Replay a plan

Before sending a plan to a tester, dry-run its step flow in the fake client (needs LuaJIT):

```sh
ct replay-flow plans/myaddon.yaml
ct replay-flow plans/myaddon.yaml --hooks plans/myaddon_hooks.lua
```

`ct replay-flow` starts a run on both Classic Era and WoW Forever and walks through every step: it injects the log lines and facts each step checks, lets automatic steps settle, and clicks Pass on manual steps. It fails (exit `1`) if:

- a step asserts the line its own result press writes (`[ct] step <id> ...`), which leaves the step unverified and stuck;
- an automatic step never settles, or a step ends with no result;
- a step loops endlessly or is never reached on either client.

It prints a warning when the card visits a step a second time so you can confirm the step text makes sense on both visits. If a plan has steps that intentionally click Undo, Fail, jump categories, or revisit a step, pass `--hooks <file>.lua` defining `verdict`, `revisits`, `action`, or `unmet`.

Because `ct replay-flow` synthesizes expected log lines itself (`evidence assumed`), it proves step flow—not that your addon actually writes those lines. It warns `evidence not derived` for checks it cannot synthesize (such as a pattern with a back-reference).

It warns `fragile log window` for a step whose absence or upper-count check (`absent`, `count.max`, `count.exactly`) reads a log with a `cap` when the step's window was not exact, or was exact only because the log held fewer lines than its cap with less than a margin to spare. The margin is a tenth of the cap and at least 10 lines. In the game your addon writes more lines than the replay does, so such a check can turn unverified there: raise the log's cap, give the step's window a distinctive line before the action, or log entries with changing times. The warning does not change the exit code.

To verify that your addon's Lua source actually contains every asserted log line and fact key, run:

```sh
ct lines plans/myaddon.yaml --addon-src MyAddon --strict
```

`ct lines` matches literal strings, tagged lines, runtime-concatenated lines (longest literal run of 8+ characters), and `string.format` strings across placeholders (when at least 8 characters and half the line come from the format string), across `equals`, `contains`, and plain parts of `pattern`. Without `--strict`, it prints missing lines and exits `0`; with `--strict`, any miss exits `1`.

## Check a plan against saved variables

Judge a plan's log and fact checks against saved variables without opening WoW (needs LuaJIT):

```sh
ct replay plans/myaddon.yaml --sv fixtures/myaddon-sv
ct replay plans/myaddon.yaml --run <run-id> --dest evidence
```

- **`--sv <dir>`** reads SavedVariables `*.lua` files from a fixture folder (anonymized, with an optional `fixture.json` containing `{"recorded": "YYYY-MM-DD", "digest": "<plan digest>"}`). It warns if `fixture.json` is missing or its digest differs from the plan.
- **`--run <run-id> --dest evidence`** replays directly against the `CheckThat.lua` and addon saved-variable copies collected with that run (account-wide files plus that run's character files only), printing each file used. Use this after revising a plan before asking for a new in-game run.

Notes on `ct replay`:
- It prints JUnit XML (or writes it with `-o <file>`) and exits `1` if any required check fails.
- Every check reads the whole log (like `scope: session`). Typos in `contains` or `pattern`, missing lines, and forbidden lines present in the log all fail.
- Window-dependent checks (`absent`, `exactly`, `max`, `missing` fact) that are not contradicted by the whole log, plus game `state` probes, are reported as `not judged offline`. Diagnostic assertions are skipped.
- A saved-variables file first collected after the run produces a warning because it may include later lines.

## Check addon code offline

A plan can include a top-level `offline:` block. `ct offline` loads your addon's TOC files in the fake WoW client and runs the scripted checks (needs LuaJIT):

```sh
ct offline plans/myaddon.yaml --addons . --client both
ct offline plans/myaddon.yaml --addons . --client both -o build/offline.xml
```

- **Where `--addons` points.** Pass `--addons .` when running from the folder that holds your addon folder. By default, `--addons` points to the folder above the CheckThat repository in a git checkout, or to the folder above your current working directory when running from an installed copy. Paths in `toc`, `tocs`, `hooks`, and `recordings` cannot escape `--addons` with `..`.
- **Clients and builds.** Declare `tocs: { era: ..., forever: ... }` and pass `--client era`, `--client forever`, or `--client both` (`both` prefixes each case with `era:` or `forever:`). Without `--client`, `ct offline` runs `offline.toc` once. Pass `--build <build>` on a single-client run when several local census builds share an interface and you want to split the nil-read report by build.
- **Output and exit codes.** `ct offline` prints JUnit XML (or writes it to `-o`), prints the nil-read report, and exits `0` on pass, `1` on a failed step, or `2` when the plan has no `offline:` block or cannot start.
- **Compiled plans.** `ct compile` strips the `offline:` block completely, so WoW never receives it and editing it does not change the plan digest.
- **Trust.** `ct offline` runs your addon's Lua with your user permissions. Only run it on addons and plans you trust.

```yaml
offline:
  toc: MyAddon/MyAddon_Vanilla.toc
  level: 7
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

Always declare `level: 7` on new offline blocks. At `level: 7`, an offline block can use:

- **Real client API surfaces and widgets.** Only functions that exist on the target client are defined (for example, `GetItemInfo` is `nil` on Forever, which uses `C_Item.GetItemInfo`). Standard Lua aliases (`strsub`, `tinsert`, `mod`), degree trig functions, and Blizzard helpers (`Mixin`, `CreateFromMixins`, `CopyTable`, `tContains`, `strtrim`, `strjoin`, `tostringall`, `date`) work; at level 7 they and many more answer as the game's do ([What the fake client models](addon-tests.md#what-the-fake-client-models)). Core widget types expose only their real methods, and common templates (`BackdropTemplate`, `UIPanelButtonTemplate`, `UIPanelScrollFrameTemplate`, `UICheckButtonTemplate`, `UIDropDownMenuTemplate`, `GameTooltipTemplate`) include their mixin methods and child keys.
- **Frames, helpers and game data (level 7).** Frames, events, combat, the clock and Blizzard's Lua helpers answer as the game's do, and the fake client has each client's measured values, enums, tables and named frames. The details are in [What the fake client models](addon-tests.md#what-the-fake-client-models); a hook step sees the same. Levels 5 and 6 keep the answers they had before level 7.
- **Item data, characters and per-character saved variables (level 7).** `uncachedItems: [6948]` starts those items with no item data: `GetItemInfo` answers nothing for them until the data comes in, as in the game in the same frame after the code that asked: the fake client delivers before its clock moves (the next `wait` step or `ctx.advance`, or inside one after the timers of a frame and before the next frame). `GetItemInfo` fires `GET_ITEM_INFO_RECEIVED`, and `C_Item.RequestLoadItemDataByID` fires `ITEM_DATA_LOAD_RESULT`. `character: { name: Main, realm: Far Away }` sets who logs in (default `Tester` on `Realm`). `perCharacter` gives other characters' `SavedVariablesPerCharacter` values, keyed `Name-Realm`; a hook's `ctx.reload({ character = { name = "Alt" } })` logs in as that character, with the account variables carried over:

  ```yaml
  offline:
    toc: MyAddon/MyAddon_Vanilla.toc
    level: 7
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
    level: 7
    mocks: { GetMoney: { returns: [0] } }
    groups:
    - label: Rich
      mocks: { GetMoney: { returns: [100000] } }
      savedVariables: { MyAddonDB: { warn: true } }
      steps: [ { call: { addon: MyAddon, entry: can_buy }, returns: [true] } ]
    - label: Poor
      steps: [ { call: { addon: MyAddon, entry: can_buy }, returns: [false] } ]
  ```

- **Events, virtual clock, tooltips, mocks, and entry calls.** Fire real client events (`event`), advance `C_Timer` callbacks on a virtual clock (`wait`), check `GameTooltip` lines (`tooltip`), mock game APIs or replay in-game recordings (`mocks`, `recordings`), and call functions registered with `CheckThat.Entry` (`call`, checking `returns` or `throws`).
- **Drift predictions (`predicts`) and spec coverage (`covers`).** Map plan step ids to offline step ids (for example `predicts: { my.step: [offline.1, offline.2.1] }`) so `ct drift` can compare offline predictions against real in-game runs ([Drift ledger](harvesting.md#drift-ledger)). If the plan uses `covers:`, pass `--specs <folder>` when your specs are not in the nearest `openspec/specs`.

For exact rules and fake-client limits, see [Offline block reference](#offline-block-reference) below.

### Lua hooks

When YAML data steps are not enough—for example to inspect `ctx.ns`, toggle combat, call internal functions directly, or run custom assertions—add a `hooks:` file to `offline:` (path relative to `--addons`). `ct compile` strips `offline:`, so hook files never ship in plan strings.

```yaml
offline:
  toc: MyAddon/MyAddon_Vanilla.toc
  level: 7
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

A `hook` step calls `hooks[name](ctx, ...args)` and supports `args`, `returns`, and `throws` just like `call`. Hooks run with Lua's full standard library, while addon handlers triggered by `ctx.fire` or `ctx.advance` still run in the restricted WoW sandbox. Nil reads inside your hook file are excluded from the addon's nil-read report.

See [The `ctx` reference](addon-tests.md#the-ctx-reference) for every field and helper on `ctx` (a plan hook can use every field except `ctx.run`). To write standalone Lua unit tests outside a plan using the same `ctx`, use `ct test` ([Test your addon's Lua](addon-tests.md)).

### Record your own calls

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

For details on bundled recordings and contributing calls back to CheckThat, see [Maintain CheckThat](maintaining.md#bundled-recordings) and [Contribute a call the bundled recordings lack](maintaining.md#contribute-a-call-the-bundled-recordings-lack).

### Offline block reference

Detailed rules and fake-client limits for `offline:` blocks at the current level (7):

- **Group step IDs and labels.** Without `groups`, `ct offline` names step N `offline.N`. With `groups`, step N of group G is named `offline.G.N` and labeled `<group label>: <step label>`. Use these exact IDs in `offline.predicts`. Each group starts from a fresh load with its own `savedVariables` (falling back to the block's), its own mock overrides, and zeroed mock call counts.
- **Load order and saved variables.** `## SavedVariables` and `## SavedVariablesPerCharacter` are `nil` while your `.lua` files run (unless `## LoadSavedVariablesFirst: 1` is set), then populated from `savedVariables` before `ADDON_LOADED`, `VARIABLES_LOADED`, `PLAYER_LOGIN`, `PLAYER_ENTERING_WORLD` (`true, false`), and `SPELLS_CHANGED` fire. `IsLoggedIn()` is `false` until `PLAYER_LOGIN`. Register `CheckThat.Entry` callbacks at `PLAYER_LOGIN` (or add `## OptionalDeps: CheckThat` in your TOC). Naming a saved variable not declared in the TOC fails the load step. Because JSON object keys are strings, test numeric table keys across a `reload` step.
- **Reload behavior and gotchas.** `{ reload: true }` fires `PLAYER_LEAVING_WORLD`, `ADDONS_UNLOADING` (`false`), and `PLAYER_LOGOUT`, serializes saved variables (keeping strings, numbers, booleans, and tables without functions or metatables), wipes addon globals/frames/entries, and reloads your addon fresh with `PLAYER_ENTERING_WORLD` (`false, true`). Mocks are re-installed and keep their call counts.
  - Shared table references come back as separate tables after a reload.
  - A self-reference (a table referring to itself or an enclosing table) is dropped during reload serialization.
  - Reload runs in the same Lua process: `_G` and the standard library tables (`string`, `table`, `math`, `bit`, `coroutine`) are restored, so changes made elsewhere—such as to a metatable—can still leak across a reload.
- **Events (`RegisterEvent` and `RegisterUnitEvent`).** `RegisterEvent` and `RegisterUnitEvent` raise if an event does not exist on the target client. `RegisterUnitEvent(event, unit, ...)` delivers the event only when its first argument matches a registered unit—for example, `RegisterUnitEvent(event, "player")` reaches your addon only when the first argument is `"player"`. An `event` step fails the load step before any file runs if the client lacks the event or if `args` has too few or too many values for a documented event (for example `{ event: { name: BAG_UPDATE, args: [0] } }`).
- **Virtual clock (`wait`).** `GetTime()` starts at `1` and `time()` at `1764028800`; `time({ year = ... })` converts a date table. `{ wait: <seconds> }` advances both clocks and runs due `C_Timer.After`, `NewTimer`, and `NewTicker` callbacks in due-time order (then creation order). Timers created during a `wait` run in that same `wait` if they come due. `NewTimer` and `NewTicker` return a handle with `Cancel()` and `IsCancelled()`. A callback that raises fails the `wait` step, and more than 100,000 callbacks in one `wait` also fail the step (catching runaway 0-second timers). The clock carries forward across `reload` (while pending timers are cleared) and resets to `1` in each `group`. Below level 7, `OnUpdate` scripts do not run; at level 7 the clock moves in frames of 1/32 second and runs them ([What the fake client models](addon-tests.md#what-the-fake-client-models)).
- **Mocks and the allow list.** From `level: 5`, you can mock any function on the target client's surface except core Lua functions (`loadstring`, `pcall`, `string.format`, `strsub`, and similar) and the fake client's frame, taint, combat, error, and timer primitives (`CreateFrame`, `hooksecurefunc`, `issecurevariable`, `InCombatLockdown`, `C_Timer.*`, and others). Below `level: 5`, only a closed built-in list of item, money, unit, vendor, trainer, and auction APIs can be mocked. Mocking a disallowed function fails the load step with `"mock <name> is not on the allow list"`, and a plan cannot extend the allow list. Mocking a function the target client lacks also fails the load step. Set `mockAfterLoad: true` to install mocks after files load (preserving file-scope `local f = f` captures). Table arguments match by value, and table returns are copied per call. Use `{ recording: "<call>" }` (not combined with `args` or `returns`) to replay recorded game answers. A group gives its own mocks to a fresh load; to change a mock's answers between the steps of one load, call `ctx.mock` in a hook step.
- **Tooltip lines and hooks (`tooltip`).** `GameTooltip` tracks lines added with `AddLine`, `AddDoubleLine`, `SetText`, `ClearLines`, `NumLines`, and `SetOwner`. Check them with `{ tooltip: { lines: 3 } }`, `{ tooltip: { contains: "Sell price" } }`, or `{ tooltip: { line: 2, equals: "Title" } }` (matching left or right text on double lines). On Era, `GameTooltip:HookScript("OnTooltipSetItem", fn)` runs when `SetHyperlink` or `SetItemByID` sets an item; on Forever, registering `OnTooltipSetItem` raises and `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)` runs `fn(tooltip, data)` instead.
- **Global taint limits.** Replacing a game global marks it insecure to `issecurevariable` permanently—even if you restore the original value later. Use `hooksecurefunc` to hook without tainting. Mocking a game global also taints it. Limits: globals are checked after every step and when `issecurevariable` is called, so replacing and restoring a global within a single step with no check in between goes unseen. Table fields remain secure, and protected calls do not raise `ADDON_ACTION_BLOCKED` offline; verify those in game.
- **Script budget, hidden globals, Lua 5.1 scan, and TOC loading.** Event handlers and timer callbacks run under an instruction budget (1 per instruction, 20 per call, failing above 100,000,000 with `"script ran too long"`). `call:` steps, the load step, and slash handlers have no script budget. While addon code runs, `io`, `os`, `jit`, `ffi`, `require`, `package`, `loadfile`, and `dofile` are `nil`, and from level 5 so is `debug` (neither client's census has it). Before loading, CheckThat scans every file the TOC loads (including XML and libraries) for LuaJIT-only syntax that WoW's Lua 5.1 rejects (`goto`, `::label::`, `\x`/`\z`/`\u{}` escapes, `LL`/`ULL`/`i` suffixes, hex floats, binary literals, numeric underscores, nested `[[ ]]`). CheckThat loads `.lua` files and follows `.xml` `<Script>` and `<Include>` entries in order (skipping comments); XML frame templates and inline `<Script>` bodies do not execute.
- **How a `hooks:` file fails.** A missing file, a file that fails to load or raises when run, a file that does not return a table of functions, a `hook:` step whose name is missing from that table, or a `hook:` step without `offline.hooks` all fail the load step before any addon file runs. The hooks file executes only after the other load checks pass.
- **Nil-read report and `--build`.** CheckThat lists every global read as `nil` by your addon's own files (excluding `Libs/`, `Libraries/`, and your `hooks:` file). This report is advisory and never fails a run. When local census manifests (`tests/manifests/*.json`) match the interface, `ct offline` splits nil reads into present in that build's census, set by addon code, and absent from it. When several builds share an interface, names stay unclassified until you pass `--build <build>` (run with `--client era` or `--client forever` rather than `--client both`, because `--build` names one build).

## Call an entry from a step

A step can call a function your addon registered with `CheckThat.Entry` ([Make your addon testable](debug-logging.md#expose-entry-points)) and check the resulting fact line:

```yaml
- id: my.add
  title: Add two numbers
  auto: true
  action: { kind: manual, text: CheckThat calls the entry. }
  expect: The step passes automatically.
  verify: [assertions]
  call: { addon: MyAddon, entry: add, args: [2, 3] }
  assertions:
  - { kind: log, source: facts, equals: '[MyAddon] entry.add=5' }
```

The plan must define the `facts` log source. The same entry can be called offline in an `offline:` block.

A step the player judges can call an entry too. The entry runs when the step opens, and the card shows its check as met before the player decides. The player's Pass is judged with the fact and the step's other checks, so a wrong answer turns Pass into Fail:

```yaml
- id: my.window
  title: The status window shows the low bag space row
  action: { kind: manual, text: Open the status window. }
  expect: The window shows the row. Select Pass.
  verify: [player, assertions]
  call: { addon: MyAddon, entry: window }
  assertions:
  - { kind: fact, source: facts, addon: MyAddon, key: entry.window, op: contains, value: bagspace }
```

- A call that opens in combat is refused, and CheckThat calls again in the same attempt once combat ends.
- A call on a step that is not `auto` requires plan revision 4; `ct compile` writes `needs: 4` automatically.

## Carry a value to a later step

A `log` check with a `pattern` can keep the value it matched with `capture: <name>`. A later step's check reads it as `{name}`:

```yaml
# step 1.3
assertions:
- kind: log
  source: debug
  pattern: '^vendor learned: .- %(npc (%d+)%)'
  capture: npc
# step 6.2, after /reload
assertions:
- kind: log
  source: debug
  contains: 'vendor kept: npc {npc}'
```

Good to know:
- The value is the first capture of the pattern on the last matching line, or the whole match when the pattern has no capture. It is kept only when the check passes in a recorded result.
- `{name}` works in `equals`, `contains`, `pattern` (the value is escaped) and `value`. A filled `value` compares as the type of what the check reads: a number for a number fact or global, `true`/`false` for a boolean, and text for `contains`, `matches`, `frame-text`, `bind-location` and text globals.
- A pattern (or `matches` value) that reads `{name}` must stay within 200 characters with each value at its longest (80 characters, 160 once escaped). Validation refuses a longer one; use `contains` or `equals` instead.
- Only names the plan captures are placeholders; other `{text}` stays literal. A name is captured once in a plan, and only a later step may read it.
- `capture` needs a `log` check with `pattern`, without `absent` or `count`. Names are a letter followed by letters, digits or `_`, at most 32 characters.
- The value belongs to the run and survives `/reload`. Only a capturing step with a pass or partial result gives it: Undo, a rerun or a Redo that does not pass takes it back. A check whose value is missing is unverified, never a pass.
- `ct replay-flow` writes the filled line, `ct replay` carries the value from step to step, and `ct lines` looks for the literal part of a line that holds `{name}`.
- `capture` requires plan revision 4; `ct compile` writes `needs: 4` automatically.

## Check what the plans cover

```sh
ct coverage plans/myaddon.yaml --addon-src MyAddon [--specs <dir>] [--tests <dir>] [--harness] [--evidence [--dest evidence]] [--format md|json]
```

Pass one or more plan files for the same addon (the addon's slash prefixes must be listed in `commands:` unless CheckThat already knows them). `ct coverage` scans your addon's Lua source—so refactoring how commands or settings are declared can change what it finds—and reports which slash subcommands, setting keys, and spec requirements are covered by plan steps or left unused:

- **Subcommands** are extracted from `cmd == "name"` checks in `Slash*.lua` files and every Lua file your TOC lists (following `.xml` includes, skipping `Libs/`). A step covers a subcommand when its action text, `commands`, macro, `setup`, or `cleanup` mentions `/<prefix> <name>`. Addons that dispatch `SlashCmdList` another way are not extracted automatically, and finding no subcommands fails `ct coverage` with an error.
- **Settings (source scan)** are extracted from AceConfig option tables (`key = { type = "toggle", ... }` or helper calls like `add(group, "key", { type = "toggle", ... })`) and dotted keys in `Settings*.lua` tables (`["a.b"] = {`), skipping `Libs/` and `Locales/`. A step covers a setting when a slash command, fact key (or its trailing dotted parts), or state probe (`name` or `path`) names it.
- **Settings (`--harness`, needs LuaJIT)** loads your addon's TOC in the fake client (running your addon's Lua, so use only addons you trust) and reads every value-holding AceConfigRegistry-3.0 option (`toggle`, `range`, `select`, `multiselect`, `input`, `color`, `keybinding`) keyed by setting name alone, so two settings with the same key in different groups count once. Results are merged with the source scan; the report prints `settings read from: registry (N tables, X.toc) and the source`, or `source (<reason>)` if the registry is empty or loading fails. It prefers `*_Vanilla.toc` (else the first TOC) and stops after 60 seconds.
- **Requirements** come from `### Requirement:` headings in `openspec/specs/*/spec.md` next to your addon folder (or `--specs`). Declare coverage on sections or steps with `covers:`:

  ```yaml
  sections:
  - id: bags
    covers: [Bag updates are counted]
    steps:
    - id: bags.count
      covers: [Bag count survives reload]
  ```

  `ct validate` checks every `covers:` name against your specs, and `ct compile` strips `covers:` before encoding.
- **Unit tests** also count toward spec requirements: add `-- covers: <Requirement name>` comments above tests in your `tests/*.lua` files (next to the addon folder, or `--tests`; folders named `fixtures` are skipped). A trailing ` -- note` is ignored.
- **Live results (`--evidence`)** joins the newest finished collected run of each plan, marking each covered item `passed`, `failed` (failed or unverified), or `never-run` (for plan steps only, not unit tests).

## Good logs make good plans

A step can only verify itself automatically when your addon writes a clear log line or reports a fact. See [Make your addon testable](debug-logging.md).

Because a plan can read globals listed in `logs:` or `global-value` checks, the start screen lists every global the plan reads before a tester begins. Name only the globals your plan needs.

## Time between two lines

A `log-sequence` check verifies that lines appeared in order. Any item after the first can add `within` (whole seconds from `1` to `600`) to require it to appear within that many seconds of the previous item:

```yaml
logs:
  debug: { global: MyAddonDB, path: global.log.entries, format: entries, cap: 300 }
# in a step:
  assertions:
  - kind: log-sequence
    source: debug
    sequence:
    - contains: "[merchant] sell started"
    - { contains: "[merchant] sell done", within: 2 }
```

- `within` is rejected on the first sequence item because there is no earlier line.
- The log source must store timestamps (`format: entries`, where each entry is `{ t = <seconds>, msg = "<line>" }`).
- A line that arrived late, never arrived, or came from a log without timestamps leaves the check `unverified` (`sequence stopped at item N`), never `fail`.
- `within` requires plan revision 3; `ct compile` writes `needs: 3` automatically.

## Read the game state

A `state` check reads a live value from WoW and compares it using fact operators. Probes are read-only and work in combat.

| Probe | Reads |
| --- | --- |
| `addon-loaded` | Whether an addon is loaded, by folder name (`name`). |
| `global-value` | A global (`name`), or a dotted field inside a table global (`path`). |
| `frame-shown` | Whether a named frame is visible (`name`). |
| `money` | The player's money in copper. |
| `bag-free-slots` | Free slots across bags 0–4 summed, or one bag with `bag: 0..4`. |
| `item-count` | Count of an item in bags by item `id`. |
| `frame-text` | Text of a named frame (`name`), truncated to 80 characters. |
| `bind-location` | The place your Hearthstone is bound to, as text, truncated to 80 characters. |
| `in-combat` | Whether you are in combat: `true` or `false`. |

```yaml
assertions:
- kind: state
  probe: money
  op: ge
  value: 100
- kind: state
  probe: bag-free-slots
  bag: 0
  op: ge
  value: 5
- kind: state
  probe: item-count
  id: 6948
  op: ge
  value: 1
- kind: state
  probe: frame-text
  name: MyAddonFrame
  op: contains
  value: Ready
```

Good to know:
- Missing or hidden (secret) values read as unknown and leave the check `unverified`, never `0` or `false`.
- `bag` accepts `0` (backpack) through `4`; bank bags are excluded. `item-count` counts bag items only.
- On Era, `bag-free-slots` includes specialized bags (quivers, ammo pouches, soul bags).
- Failed `money` checks never save the observed copper amount in results.
- `frame-text` frames are listed on the start screen alongside globals because their text can appear in results.
- `money`, `bag-free-slots`, `item-count`, and `frame-text` require plan revision 3 (`needs: 3`); `bind-location` and `in-combat` require revision 4 (`needs: 4`).
- `in-combat` answers unknown, never `false`, when the game cannot say. Use it to prove a step ran in or out of combat.

## Categories

```yaml
categories:
- id: bank
  title: Bank
- id: mail
  title: Mail
sections:
- id: s1
  title: Bank steps
  category: bank
  steps:
  - id: bank.open
    category: mail
```

Without `categories:`, each section acts as its own category. With `categories:`, every step must belong to one (directly or via its section). Category ids use lowercase letters, digits, `.`, `_`, or `-`, must not collide with any step id, and must not be `failed` (reserved for `/ct rerun failed`).

## Unit-test checks

Use `assertions` to check typed fact values, counts, and quiet error logs ([Feature reference](features.md#unit-test-checks)):

```yaml
logs:
  facts: { global: CheckThatDB, path: global.facts, format: strings, cap: 300 }
  errors: { global: CheckThatDB, path: global.errors, format: strings, quiet: true, cap: 100 }
  blocked: { global: CheckThatDB, path: global.blocked, format: strings, quiet: true, cap: 50 }
# in a step:
  assertions:
  - kind: fact
    source: facts
    addon: MyAddon
    key: freeSlots
    op: between
    value: [1, 5]
  - kind: fact
    source: facts
    addon: MyAddon
    key: ratio
    op: approx
    value: 0.5
    tolerance: 0.01
  - kind: fact
    source: facts
    addon: MyAddon
    key: sold
    op: exists
    count: { min: 2 }
  - kind: log
    source: errors
    pattern: "%[MyAddon%]"
    absent: true
```

Each line in `CheckThatDB.global.errors` carries the addon name from its file path (`<time>.<n> [MyAddon] <message>`, or `[?]` if no path is present). Use `pattern: .` with `absent: true` to require zero errors from any addon, or `pattern: "%[MyAddon%]"` to scope to your own addon.

- **Lua patterns.** A `pattern` (or `matches` value) can be up to 200 characters. `ct validate`, `ct compile`, and `/ct import` reject syntactically invalid Lua patterns (unclosed `(` or `[`, trailing `%`, invalid back-reference, NUL byte). Simple patterns use WoW's `string.find`; complex patterns run under a step budget so a pathological line cannot freeze the client and instead leaves the check `unverified`.
- **No `null` values.** Text, list items, and `value` cannot be YAML `null`; `ct validate` reports the exact path.
- **Compiled size limit.** `ct compile` fails if the encoded string exceeds 120,000 characters.
- **Parameterized steps (`cases`).** Expand one step template across a list of values (`{{var}}`), producing step ids `<id>.<case>`:

  ```yaml
  - id: bind
    title: Bind a {{slot}} item
    expect: Chat says the {{slot}} item is bound.
    cases:
    - { id: cloth, vars: { slot: cloth } }
    - { id: mail, vars: { slot: mail } }
  ```

- **In-game self-test command.** Add a slash command (such as `/my selftest`) that runs live checks and reports facts, then trigger it from an `auto: true` step with **Run**.

## Facts from the addon under test

When a result is a value or has no debug log line, report it with `CheckThat.Report("MyAddon", "bagFull", true)` ([Make your addon testable](debug-logging.md#publish-a-fact)). Add CheckThat's facts list under `logs:` and assert with `kind: fact` (recommended for typed comparisons) or `kind: log`:

```yaml
logs:
  facts:
    global: CheckThatDB
    path: global.facts
    format: strings
    cap: 300
# in a step:
  assertions:
  - kind: log
    source: facts
    equals: '[MyAddon] bagFull=true'
```

With `auto: true`, the step passes automatically when your addon reports the fact after the step opens.

## Older offline levels

New plans always use `level: 7`. Older plans keep their declared `offline.level` so stricter fake-client checks do not break existing tests:

| Level | What it adds |
| --- | --- |
| 1 (default when omitted) | Baseline fake client (`GetBuildInfo` returns `11507`, `issecurevariable` returns `false` for every name). `ct offline` prints a warning. |
| 2 | Reads `## Interface:` from the TOC for `GetBuildInfo`; `issecurevariable` returns `true` for fake-client globals and `false` for addon globals. |
| 3 | Real TOC load order, `savedVariables`, `reload` steps, and `groups`. |
| 4 | Client event lists with payload validation, plus virtual clock and `wait` steps (`C_Timer`). |
| 5 | Client API and widget surfaces, `tocs` (`--client`), `recordings`, `tooltip` steps and hook paths, Lua `hooks`, script-time budget, and broad API mocking. |
| 6 | Persistent taint tracking for replaced or mocked game globals. |
| 7 (current) | Frames, events, combat, addon metadata and clocks that answer as the game's do, the game's own Lua helpers, and the client's measured game data: values, strings, enums, the tables beyond `C_` and named frames. Dialogs (`StaticPopup_Show`), chat output, slash commands and message filters, attributes and state drivers, tooltip text regions, item data that loads later (`uncachedItems`), and other characters (`character`, `perCharacter`). |
