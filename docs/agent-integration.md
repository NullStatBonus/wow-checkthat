# CheckThat integration contract for coding agents

This file is for coding agents, not for people. An addon author points an agent at it with one instruction, such as "Bring this addon's CheckThat integration up to date with https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/agent-integration.md". The agent then reads the addon's repository, compares it with this contract, and adds or updates everything below that the addon lacks. People should read [Make your addon testable](debug-logging.md) and [Add CheckThat to an existing addon](adopting.md) instead. `examples/HelloCT` is a 30-line starter for people; it is not a model of this contract.

Fetch this file fresh each time from the URL above. Its numbers change when CheckThat adds to its contract, and a test in the CheckThat repository fails until this file matches the code.

## Current contract

```ct-integration
doc: 9
checkthat: 1.5.0
api: 5
plan_revision: 5
offline_level: 9
ctx_api: 8
```

| Key | Meaning | Where the addon meets it |
| --- | --- | --- |
| `doc` | Revision of the integration rules. All rule changes in one PR or release share one revision. | The stamp (below). |
| `checkthat` | Newest released CheckThat addon and toolkit. | Tools the author installs. |
| `api` | `CheckThat.API_VERSION` in game and in `ct test`. | The bridge file. |
| `plan_revision` | Newest plan format revision. `ct compile` writes `needs:` for it. | `plans/*.yaml`. |
| `offline_level` | Newest `offline.level` of a plan's offline block. | `offline:` blocks. |
| `ctx_api` | `ct.API` in `ct test` files: the `ctx` hook API. | `ct test` files. |

### Which CheckThat each feature needs

A tester's CheckThat must be at least this version for a plan to import, and the author's toolkit at least this version for `ct` to accept it.

| Feature | CheckThat |
| --- | --- |
| api 1 (`Report`) | 0.9.0 |
| api 2 (`Entry`) | 0.18.0 |
| api 3 (`OnRun`, `ActiveRun`) and api 4 (`Commands`) | 1.0.0 |
| plan revision 2 (`commands:`) | 1.0.0 |
| plan revisions 3 and 4 (`within`, the state probes, `call:` on a player step, `capture`) | 1.1.0 |
| offline level 7, `ct test` and ctx 1 | 1.1.0 (toolkit) |
| offline level 8 and ctx 2 (`ctx.addonSent`, `ct.test` option `level`) | 1.2.0 (toolkit) |
| offline level 9 and ctx 3 (`ctx.character`, `ct.test` option `state`) | 1.3.0 (toolkit) |
| ctx 4 (`ct.test` option `failOnError`) | 1.3.1 (toolkit) |
| api 5 (`Snapshot`, `step.suite`) and plan revision 5 (1-item checklists, `background`, read-only UI/CVar/tooltip/taint probes, `snapshot`) | 1.4.0 |
| ctx 5 (`ct.test` option `predicts`, `ct drift --tests`, `ct capture-drift`, `ct mutate`, `ct census-diff`) | 1.4.0 (toolkit) |
| ctx 6 (behavioral UI primitives `ctx.click`, `ctx.hover`, `ctx.leave`, `ctx.type`, `ctx.key`, `ctx.drag`, `ctx.scroll`, `ctx.tooltipLines`, `ctx.assertClean`, `ct test --confidence`) | 1.4.0 (toolkit) |
| ctx 7 (`ct.test` options `delayedServer` and `scenario`, `ctx.settle()`, `ct test --confidence-min`, `guessedKeys` reporting) | 1.4.0 (toolkit) |
| ctx 8 (explicit spellcast results in `ctx.character`, `ctx.namedTextColors` and Forever `ctx.itemTextColors`) | 1.5.0 (toolkit) |

## Procedure

Do these steps in order. Stop and ask the author where a step says so.

0. **Check the tools.** Run `ct doctor --tools`. Its first line names the toolkit, such as `tools: CheckThat 1.1.1`. If that version is older than `checkthat:` above, stop and ask the author to update the toolkit ([setup.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/setup.md)). Do not apply a row the installed tools reject. Never run plain `ct doctor`: it reads the author's game folders and prints account and character names.
1. **Read the stamp.** Look in the addon repository's `AGENTS.md` (or `CLAUDE.md` when there is no `AGENTS.md`) for the line `CheckThat integration: doc <n>, api <n>, plan <n>, offline <n>, ctx <n>`. No stamp means every number is 0. The stamp records the contract the integration was last checked against, not the level each offline block declares. `ct validate` and `ct doctor --tools` also read the stamp (`AGENTS.md`, then `CLAUDE.md`) from the current folder and its parents up to the one with `.git`, or from the current folder alone outside a repository, and warn when a number is below the toolkit's. They never fail on it.
2. **Inventory the addon.** Find the TOC files, the debug log (its saved variable, path, format `strings` or `entries`, buffer cap, and whether it is per character), every existing `CheckThat` reference and integration file, the slash commands (`SLASH_<NAME><n>` globals), `plans/` and each plan's hooks file (`plans/<name>.hooks.lua`), every folder that holds `ct test` files (files that name `ct.test`), any other test harness, `Makefile` targets that run `ct`, CI files, and `.gitignore`. **Ask the author** before you add a slash command, a saved variable, a setting or a debug log the addon does not have, and before a change that raises a plan's `needs` (see the table above).
3. **Apply each upgrade** in [Upgrades](#upgrades) whose number is above the stamp, oldest first.
4. **Check the invariants** in [Rules](#rules) across the whole integration, not only what you changed.
5. **Run the gate** in [Verify](#verify). Fix every finding the Verify notes do not tell you to report instead.
6. **Write the stamp** with the numbers from [Current contract](#current-contract), and the `AGENTS.md` section from [Agent instructions for the addon](#agent-instructions-for-the-addon). Write it only when every Verify command that applies ran and passed. Otherwise keep the old stamp and say what is still open.
7. **Report** what you added, what you changed, what you could not run and why, which in-game checks are still owed, the plan to give a tester (`build/<name>.ct`), and the oldest CheckThat that plan imports into (the table above, from its `needs`).

## Rules

These hold at every contract number. A change that breaks one is wrong even when every command passes.

- **CheckThat is optional.** The addon behaves the same for a player without CheckThat, also one who removed it during a run, or one with an older CheckThat. Guard every call: `if CheckThat and CheckThat.Report then ... end`. Test the `missing` and `late` cases, and `{ api = n }` below the newest function the addon calls when the installed `ct test` accepts it (see [Tests](#tests)).
- **Detect features by name, not by number.** Check that the function exists (`CheckThat.Commands`), as in the bridge file. Use `API_VERSION` only for a log line or a test. Never branch on the client's name: check whether a game function exists.
- **One integration file.** Put every `CheckThat.*` call in one file listed in every TOC. A new one is `<Addon>/CheckThatBridge.lua`; an existing single integration file keeps its name and place. Register at `PLAYER_LOGIN`, which works in any load order. `## OptionalDeps: CheckThat` is optional: add it only when the addon needs the `CheckThat` global while its files load, and only when its testers run CheckThat 1.0.0 or newer (older CheckThat lists some addons in its own `OptionalDeps`). If the addon finds CheckThat from `ADDON_LOADED`, keep a login check too.
- **Every call is cheap and never raises.** Each API function returns `true` or `false` (or `nil` for `ActiveRun`) and never raises, so it needs no `pcall`. An addon that wraps its calls in `pcall` anyway, to turn its integration off cleanly, keeps that design. Do not retry on `false`. `Report` returns `false` whenever no run is open: ignore that. For `Entry`, `OnRun` and `Commands`, log a `false` once in the addon's debug log.
- **Test settings never outlive a run.** This applies when the addon changes the player's settings for a run (`EnterTestMode`). At the start, it puts the player's settings aside in its saved variables, with the `runId` that turned test mode on. It does that once per run: a second `start` for the same run (after a `/reload`) keeps the copy it has. It gives back exactly that copy, and drops changes made during the run, on every `end` (`ended`, `replaced` or `deleted`) and at login when `ActiveRun` is `nil`, when CheckThat is missing, or when CheckThat has no `OnRun`. Data the addon records (counts, learned places, history) is not a setting and stays. Test settings that the player turned on by hand, with no run marker, stay on. An addon whose runs change no settings needs none of this. Prove it with `ct test` (see [Tests](#tests)): no plan step can see what happens at the end of its own run.
- **No personal data.** Log lines, facts and entry results never hold character names, realm names, BattleTags, chat text or guild names. They reach exported results.
- **No input automation.** A plan never clicks, presses keys or runs protected actions for the player. Slash commands in a plan come from the addon's own commands. Never add `/run`, `/script`, `/dump` or `/console`.
- **Stable log lines.** Plans match log text. Rewording a checked line is a plan change in the same commit, checked with `ct lines --strict`.
- **Stable step ids.** Never rename, renumber or reuse a step id in a plan. Add new ids.
- **Plan text is not Markdown.** Player-visible plan text uses WoW color codes (`|cff99ccff/my debug on|r`), never backticks or `**`.
- **Unit tests before plans.** Prove logic with `ct test` in the fake client. Keep plan steps for what only the game shows: drawing, protected actions, real server data.
- **Prefer automatic steps.** A step that a log line, a fact or an entry proves is an `auto` step. A player-judged step is for what only eyes on screen can confirm.
- **Keep the addon's own design.** Where the addon already meets a rule another way (its own test settings, its own harness, a pinned CheckThat in CI), keep it. Change only what this contract asks for.
- **Keep generated files out of Git.** `build/`, `evidence/` and `.ct.env` are in `.gitignore`.

## Public API

`CheckThat` is a global table. Every function below is in it from the `api` number in the first column on.

| Since api | Function | Returns | Contract |
| --- | --- | --- | --- |
| 1 | `Report(addon, key, value)` | boolean | Records `[addon] key=value` in `CheckThatDB.global.facts` while a run is open; `false` and nothing recorded otherwise. `addon` 1-32 of `A-Za-z0-9_-`; `key` 1-48 of those and `.`; `value` a boolean, a finite number, or a string up to 120 characters with no control characters. 30 facts per addon per second; 300 kept. Pass numbers as numbers. |
| 2 | `Entry(addon, name, fn)` | boolean | Stores `fn` under `name` (1-42 of `A-Za-z0-9_-.`). A plan step with `call: { addon, entry, args }` calls it once when the step opens and records the fact `[addon] entry.<name>=<result>`. A call that opens in combat records `refused: in combat` and runs again when combat ends. `args` holds at most 8 text, number or boolean values. Return a number, a boolean or short text: the fact keeps 100 characters, several return values are joined with commas, and no return value is `(none)`. A throw is recorded as the fact (`threw: ...`), not raised. `ct offline` and `ctx.entry` call it too. |
| 3 | `OnRun(addon, fn)` | boolean | One callback per addon; a later call replaces it. `fn("start", info)` and `fn("end", info)` for the current character's open run of a plan for this addon, in `pcall`. `info`: `plan`, `digest`, `runId`, and on `end` a `reason` of `ended`, `replaced` or `deleted`. A reload sends no `end`; `start` comes again after it, so `start` must be safe twice. `Report` inside `end` records nothing. |
| 3 | `ActiveRun(addon)` | string or nil | The plan title of the current character's open run for this addon, else `nil`. Call it at login to undo test settings left from a run that ended while the addon was off. Without CheckThat there is no `ActiveRun`: undo them then too. |
| 4 | `Commands(addon, list)` | boolean | Declares 1-8 slash prefixes (`{ "/my" }`); a later call replaces the list. Each prefix is one word after the slash (letters, digits, `_`). A denied command makes the whole call `false`: `/run`, `/script`, `/dump`, `/console`, `/reload`, `/reloadui`, `/macro`, `/api`, `/logout`, `/quit`, `/exit`, `/camp` and the frame and event inspectors. So does a command CheckThat ships for another known addon. A plan for the addon may then offer these commands as Run buttons. |
| 5 | `Snapshot(addon, key, tbl)` | boolean | Stores a bounded in-memory copy of `tbl` (at most 64 snapshots, 64 keys per table, depth 4, primitive leaves) for `snapshot` assertions without writing raw tables to `CheckThatDB.runs`. |
| 1 | `API_VERSION` | number | The api number. It only rises, and only when something is added. |

CheckThat also records, with no call from the addon, while a run is open: Lua errors in `CheckThatDB.global.errors` (`<time>.<n> [<addon>] <message>`, 100 kept) and blocked or forbidden actions in `CheckThatDB.global.blocked` (50 kept). A plan reads both as quiet `strings` logs. Full contract: [contracts.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/contracts.md).

## Bridge file

Start from this file for a new integration. Keep only the parts the addon uses, and keep every guard.

```lua
-- <Addon>/CheckThatBridge.lua: every CheckThat call of this addon. Each is guarded, so the addon works without CheckThat.
local addonName, ns = ...

local function register()
    local CT = CheckThat
    if not CT then
        if ns.LeaveTestMode then ns.LeaveTestMode() end -- CheckThat was removed or turned off: no run can be open
        return
    end
    if CT.Commands then CT.Commands(addonName, { "/my" }) end
    if CT.Entry then
        -- major*10000 + minor*100 + patch, for the version step of every plan
        CT.Entry(addonName, "version", function() return ns.VERSION_NUMBER end)
    end
    if CT.OnRun then
        CT.OnRun(addonName, function(event, info)
            if event == "start" then ns.EnterTestMode(info.plan, info.runId) else ns.LeaveTestMode() end
        end)
    end
    -- No open run, or a CheckThat without the run hook: give back what an earlier run left
if ns.LeaveTestMode and not (CT.OnRun and CT.ActiveRun and CT.ActiveRun(addonName)) then ns.LeaveTestMode() end
end

-- Registering at PLAYER_LOGIN works whether CheckThat loads before or after this addon.
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", register)

function ns.Fact(key, value)
    if CheckThat and CheckThat.Report then CheckThat.Report(addonName, key, value) end
end
```

- The addon's folder name (`addonName`) is the plan's `addon:` and the name every call uses. It must be 1-32 of `A-Za-z0-9_-`. A longer name, or one with `.` or `!`, gets `false` from `Report`, `Entry`, `OnRun` and `ActiveRun`. `Commands` follows the plan's name rule (up to 64 characters, `.` and `!` allowed), so it and plans on the addon's own debug log still work. Integrate with those and tell the author.
- Call `ns.Fact` at the decision point for a typed result that has no log line, or whose number a plan compares (`between`, `ge`).
- `EnterTestMode` and `LeaveTestMode` are the addon's own; add them only when a plan needs test settings, and ask the author first. `LeaveTestMode` must be safe when not in test mode, and must leave test settings alone that no run turned on (see Rules).
- Read the version number from the TOC (`C_AddOns.GetAddOnMetadata` or `GetAddOnMetadata`, whichever exists) or keep it beside the TOC version, and test that they match.

## Debug log

A plan proves most steps from the addon's debug log. The addon needs one before a plan can have automatic steps; ask the author before you add one.

- Off by default, with `/<cmd> debug on`, `/<cmd> debug off`, `/<cmd> log` (a copyable window) and `/<cmd> log clear`. Hard failures that turn a feature off are logged even when debug is off.
- A bounded list in saved variables (a few hundred lines), oldest dropped first. Format `strings` (`"[area] text"`) or `entries` (`{ t = <epoch seconds>, msg = "[area] text" }`). Only `entries` supports `within` timing in a sequence.
- One fact per line, written at the decision point, with the values that prove it. Log refusals and skips too: an `absent` check needs a line that proves the code path ran.
- The plan's `logs:` entry names the exact saved variable, path, format and `cap` (the buffer size).

Details and examples: [debug-logging.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/debug-logging.md).

## Plans

A plan is `plans/<name>.yaml`, compiled with `ct compile` to `build/<name>.ct`, a `!CT1!` string the tester imports with `/ct import`.

- Write and revise plans with the `ct-test-plan` skill when it is installed ([skills.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/skills.md)); read finished runs with `ct-verify`. Without the skills, follow [authoring-plans.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/authoring-plans.md) and validate with the format in [test-plan.schema.json](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/schema/test-plan.schema.json).
- **First step: the version check.** With a `version` entry, an `auto` step that calls it and checks the fact. `value` is the version under test as `major*10000 + minor*100 + patch` (1.2.3 is 10203); raise it with each release (`ct validate --addon-src` warns when it is older than the TOC):
  ```yaml
  - id: my.version
    title: Check the MyAddon version
    action: { kind: manual, text: Nothing to do. CheckThat reads the version. }
    expect: the version is the one under test.
    auto: true
    call: { addon: MyAddon, entry: version }
    verify: [assertions]
    assertions:
    - { kind: fact, source: facts, addon: MyAddon, key: entry.version, op: ge, value: 10203 }
  ```
  Without a `version` entry, a player step that reads the version in the AddOns list.
- **Last step: no Lua errors.** A step that checks the quiet `errors` source with `scope: run`, `absent: true` and `contains: "[<Addon>]"`. Use `contains`, not a pattern: `-` in an addon name is a pattern character. As an `auto` step it needs a `timeout`, because an absence is judged at the end; a step the player judges needs none:
  ```yaml
  - id: my.errors
    title: No Lua errors
    action: { kind: manual, text: Nothing to do. CheckThat checks the errors of this run. }
    expect: no Lua error from MyAddon.
    auto: true
    timeout: 5
    verify: [assertions]
    assertions:
    - { kind: log, source: errors, contains: "[MyAddon]", absent: true, scope: run }
  ```
- Log sources for CheckThat's own lists:
  ```yaml
  logs:
    facts: { global: CheckThatDB, path: global.facts, format: strings, cap: 300 }
    errors: { global: CheckThatDB, path: global.errors, format: strings, quiet: true, cap: 100 }
    blocked: { global: CheckThatDB, path: global.blocked, format: strings, quiet: true, cap: 50 }
  ```
- Leave `needs:` out of the YAML; `ct compile` writes it from the keys the plan uses.
- `commands:` lists the addon's slash prefixes so its steps get Run buttons. It raises the plan's `needs` to 2 (CheckThat 1.0.0). When CheckThat already ships a list for the addon, Run buttons work without it: add it only when the author accepts that minimum.
- Keep a plan short: about 25 steps, 10 a section. Split large addons into a foundation plan and feature plans.

## Tests

`ct test <AddonFolder> --tests <folder>` runs the `test_*.lua` files that name `ct.test` in a fake Era and Forever client. Each test file starts with `local ct = ...`. Reference: [addon-tests.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/addon-tests.md).

At level 9, `ctx.drag` runs one synchronous drag. A visible frame can transfer capture during `OnDragStart` with `InterceptStartDrag(delegate)`. The delegate receives `OnDragStop`. Calling `AbortDrag()` on the owner during start ends the drag before movement. With a delta and a positioned source, the pointer starts at the frame center. After capture transfers, the delegate receives one update at the destination with zero elapsed time. The simulator does not measure native input timing.

Cover the integration itself with these tests, and keep them passing. Use the `Report` test only when the addon calls `Report`, and the test-mode test only when it has test settings:

```lua
local ct = ...
ct.test("the version entry answers", function(ctx)
    ctx.ok(type(ctx.entry("version")) == "number", "entry.version is a number")
end)
ct.test("a fact is recorded only during a run", function(ctx)
    -- trigger the behavior once with no run open, then:
    ctx.eq(#ctx.reports(), 0, "no fact before the run")
    ctx.run("start", { plan = "Test plan" })
    -- trigger the behavior that reports a fact, then:
    ctx.ok(#ctx.reports() > 0, "fact recorded")
    ctx.run("end")
end)
ct.test("works when CheckThat loads late", { checkThat = "late" }, function(ctx)
    -- the same behavior as above, with no error
end)
ct.test("works without CheckThat", { checkThat = "missing" }, function(ctx)
    -- the same behavior as above, with no error
end)
ct.test("works with an older CheckThat", { checkThat = { api = 3 } }, function(ctx)
    -- the API level below the newest function the bridge calls (3 when it calls Commands): no error
end)
```

When the addon has test settings, add these tests too. `MyAddonCharDB`, `cfg`, `testRun` and `saved` stand for the addon's own saved variable, its settings table, its run marker and the copy it puts aside; use the addon's names. Compare the whole settings table, not one key:

```lua
local ct = ...
local function own() return { threshold = 7, sound = false } end -- the player's settings, not the defaults
local function left(run) -- what a run that ended while the addon was off leaves behind
    return { MyAddonCharDB = { cfg = { threshold = 2, sound = true }, testRun = run, saved = { cfg = own() } } }
end
for _, reason in ipairs({ "ended", "replaced", "deleted" }) do
    ct.test("the run end gives the player's settings back: " .. reason, { savedVariables = { MyAddonCharDB = { cfg = own() } } }, function(ctx)
        ctx.run("start", { plan = "Test plan" })
        ctx.ok(MyAddonCharDB.testRun, "test settings on")
        MyAddonCharDB.cfg.threshold = 99 -- a change during the run is dropped
        ctx.reload() -- CheckThat sends start again: the copy put aside stays the player's
        ctx.run("end", { reason = reason })
        ctx.same(MyAddonCharDB.cfg, own(), "the player's own settings")
        ctx.eq(MyAddonCharDB.testRun, nil, "no run marker")
    end)
end
ct.test("a login with no run open gives back what a run left", { savedVariables = left("r1") }, function(ctx)
    ctx.same(MyAddonCharDB.cfg, own(), "the player's own settings")
end)
ct.test("a login without CheckThat gives back what a run left", { checkThat = "missing", savedVariables = left("r1") }, function(ctx)
    ctx.same(MyAddonCharDB.cfg, own(), "the player's own settings")
end)
ct.test("a CheckThat without the run hook gives back what a run left", { checkThat = { api = 2 }, savedVariables = left("r1") }, function(ctx)
    ctx.same(MyAddonCharDB.cfg, own(), "the player's own settings")
end)
ct.test("test settings turned on by hand stay on", { checkThat = "missing", savedVariables = left(nil) }, function(ctx)
    ctx.eq(MyAddonCharDB.cfg.threshold, 2, "test settings kept")
end)
```

Add an `offline:` block to a plan only when the plan's steps need the fake client to replay addon code (`ct offline`). New blocks declare the `offline_level` above. `offline.toc` and `offline.tocs.era` and `.forever` are paths from the repository root, such as `<AddonFolder>/<Addon>_Vanilla.toc`, so the block runs on any clone and in CI. For `ct verify-addon`, each client path must point to the same TOC that `ct test` selects for the target. Reference: [offline-and-recordings.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/offline-and-recordings.md).

## Verify

To check a known regression, use [author-selected faults](addon-tests.md#check-that-a-test-catches-a-known-defect) with `ct verify-addon --faults FILE`. Inspect `workflow.authorFaults` and `workflow.scenariosWithoutAuthorFaults` separately for each client. The shared toolkit seed count alone says nothing about which defects the addon's assertions catch.

For `ct verify-addon`, give each card at least one required assertion. Check `workflow.conditional` and `workflow.blocked` on each client. A mock can prove how the addon handles a supplied answer. Keep it out of required verification scenarios and offline blocks. Remove a critical listener or supply a wrong value in a temporary copy and confirm that the intended check fails. Keep player judgment for visual checks. For example, check the saved row and scroll offset before asking whether the label is clipped. Use a separate exploratory plan for observations with no independent evidence.

When verified scenarios depend on typed or chosen defaults and all other offline criteria pass, use `ct verify-addon --diagnostic-handoff DIR` for a focused investigation. Collect current runs first. The guide identifies the defaults and replays the selected categories. Exit 1 keeps verification open. Never use the diagnostic guide as release evidence.

Keep verdict alternatives out of Expect checkboxes. Verify the target version and collect matching open runs before handing off a focused review. Generate `ct verify-addon --handoff DIR` with the full plan. Check the original export for selection conflicts in `evidence` and, when present, `probeConflicts` before requesting another run. Treat a run as complete once every selected, applicable card has a Pass, Partial, Fail or Skip result. Collect it without requiring `/ct end`. Only matching passes earn credit. Resolve open conflicts first. Continue `pendingSteps` in the original run. Use the matching `/ct focus` command only when the guide supplies it. Pass the same trusted replay hooks to full and focused runs. Keep intentional negative results in separate exploratory replays. `ct verify-addon` rejects handled errors even when a named test sets `failOnError = false`. Check `builds` for missing, mixed or ambiguous calibration inputs before claiming live verification. Both clients must detect every seeded fault with HIGH confidence on clean controls. Verify fresh evidence across reload. Strict comparisons require automatic results for automatic steps. Use [numeric fact replay](authoring-plans.md#reproduce-a-failed-numeric-fact) for a failed measurement. Keep the visual verdict separate.

Before level 9 tests, follow the [UI source check](offline-and-recordings.md#run-blizzards-own-ui-lua-optional) for each client. In source-dependent hooks, check `ctx.uiSourceInstalled(name)` for the exact helper on each load. Report provider availability separately from behavior the tests exercised.

Run each command that applies, from the addon repository root, and fix every finding except those the notes below say to report:

```sh
ct test <AddonFolder> --tests <ct test folder>
ct validate plans/<name>.yaml --addon-src <AddonFolder>
ct lines plans/<name>.yaml --addon-src <AddonFolder> --strict
ct replay-flow plans/<name>.yaml --hooks plans/<name>.hooks.lua
ct offline plans/<name>.yaml --addons . --client both
ct compile plans/<name>.yaml -o build/<name>.ct
```

- `--tests` is the folder that holds the addon's `ct test` files (`tests`, `tests/ct`, ...). Run once for each such folder.
- Review `mockAnswers` for unmatched calls. Fix unexpected arguments or supply an explicit rule for intended empty returns. Treat matched answers as fixture data.
- Use `equipment[slot].pendingAlertStatus` for a chosen refresh on `UpdateInventoryAlertStatus()`. Supply the result explicitly. The simulator does not estimate thresholds or schedule a refresh.
- Stage `trainer.open = false` for `OpenTrainer()`. Treat the transition as chosen. Verify live NPC access separately.
- Treat `C_Widget.IsRenderableWidget(object)` as a chosen region type check. Hidden regions qualify. Verify visibility and drawing separately.
- Level 9 lists widget actions that only record calls under `typedDefaults` as `widgetMethods.<name>`. A recorded `RefreshCamera` cannot verify the displayed view.
- Treat recorded requests for support, surveys, channel silence, quest pin overlap, specialization removal and Discord authorization or lobby updates as partial evidence. These addon calls limit confidence to PARTIAL even with explicit fixtures.
- For `templates.<name>` in `chosenDefaults`, check the addon XML load order and the local Blizzard UI source for that client. Missing frame templates cap level 9 confidence at PARTIAL.
- For reviewed inventory entries, `modelScope=request-only` verifies at most an outbound request. Level 9 caps confidence at PARTIAL when addon code calls that provider. Use `ctx.state({restrictedRequests={}})` to check for target toggle or outage attempts during combat and wind debug menu attempts on Forever. Check acceptance separately. A simulated outcome or an empty scope cannot establish live behavior.
- Let every assertion with a required label finish successfully. Catching an error during comparison or message formatting leaves the label unverified even if another attempt passes.
- Pass a callable to `ctx.raises`. Match the message in a required `ctx.raises` assertion. Text found only in a Lua source location or stack traceback cannot verify a scenario.
- Use `ctx.same` for stored fields. A key supplied only by `__index` cannot verify a required structural check. Test effective values with `ctx.eq`.
- Review `measurementInventory` for the bundled templates on each client. Check `measuredCalls` by client and API for actual usage. Use `--require-current-measurements` to reject approximate, redacted or unattributed measured answers. A `redacted` count means that even an exact input can return a privacy placeholder. Use explicit fixture state for that dependency. Check argument count and types when `nearest` appears even with a matching template key. It permits an empty measurement set. Keep scenario and confidence checks separate.
- Review `chosenDefaults` in the confidence report. Test each relevant assumption with explicit inputs or a measured answer before relying on it.
- For Forever [relative imports](addon-tests.md#request-traces-and-client-services), list the exporting Lua file first in the TOC. Test the returned value and its use in the consumer.
- When testing a mount unlock, add a newly collected mount ID. Replacing a list with the same collected IDs produces no unlock callback. For quest abandonment check the quest ID on both clients and the replay flag on Forever.
- For [instance, map and service callbacks](addon-tests.md#instance-map-and-service-callbacks), supply reset times and service responses explicitly. Keep live availability and timing separate from offline callback coverage.
- For [calendar and auction responses](addon-tests.md#calendar-and-auction-responses), distinguish a dropped query from a failed response. Forever browse callbacks supply a nil item key. Item searches supply a key.
- Use [collection and service notices](addon-tests.md#collection-and-service-notices) to test social errors and token prompts on both builds. Forever also supports pet battle changes, scene unlocks and Runeforge updates. Seed the prior snapshot before testing a change.
- For [equipment warnings and server notices](addon-tests.md#equipment-warnings-and-server-notices), keep an item in its source slot through the confirmation. Supply inbound auction, chat and overflow notices explicitly.
- Use [party and service callbacks](addon-tests.md#party-and-service-callbacks) for pending invitations, lockouts, talent updates, token status and incoming diagnostics. An explicit failure notice tests how the addon responds. It cannot establish a native limit or service outcome.
- To test [speech playback](addon-tests.md#speech-playback), first queue a configured voice. Use `ctx.state({voicePlayback={utteranceID=1,playing=true}})` for playback and a separate snapshot to finish or fail it. This exercises the callbacks without playing audio.
- For [service refreshes](addon-tests.md#service-refreshes), supply consecutive snapshots. Keep `ctx.state` chat connectivity and regional restrictions separate from `ctx.character` Battle.net, guild and club state. A full Battle.net block list needs an explicit `social.blockLimitReached` result.
- Use the [incoming message fixtures](addon-tests.md#incoming-messages) for received notices. On Forever, set `channels[i].leavePrevented = true` through `ctx.character` and call `LeaveChannelByName` to test a refused leave. Assert the channel remains joined.
- Exercise [incoming chat and addon messages](addon-tests.md#incoming-messages) separately from outbound capture. Check prefix registration, raw line queries and filtered display independently.
- Check callback arguments after delivery. Capture values in the handler and assert them in the test hook. A handled callback error can leave a hook running.
- For critical event paths, pair [required checks](addon-tests.md#require-specific-outcomes) with `eventSequence`. Require source `simulator` for a modeled transition or `injected` for direct `ctx.fire` delivery. Assert the effect of each payload separately.
- Review `eventPayloads.EVENT_NAME` in `chosenDefaults` per client. Check simulator and injected arguments against the matching event catalog. A registration-only entry cannot establish a native payload even when the listener test passes.
- Leave out `--hooks` when `plans/<name>.hooks.lua` does not exist. When running `ct verify-addon`, pass the same trusted hook file as for `ct replay-flow`. For a separate comparison with both local pinned Blizzard UI trees use `--ui-source`. Check `uiSourcePin` and positive provider counts per client. Flow replay remains independent of those trees. Each selected step must pass on each applicable simulator. A hook must let automatic checks settle themselves.
- Run `ct offline` only for a plan with an `offline:` block. `--client both` needs `offline.tocs`; without it, leave the option out.
- A `ct lines` miss on a line the addon builds at run time is not a defect: do not change the addon or weaken the check. Report it. `ct lines` proves a format string's value only when it is a string of 3 or more characters quoted in the same file as the format string. It still misses a concatenation (`"popup: " .. kind`), a value passed in from another file (a shared logger, an enum table), a shorter value (`"on"`), a number and `tostring(...)`.
- Assert a log line from its start (`pattern: '^items: vendor .* %-> flagged$'`), not with a `contains` on a fragment of its end (`'-> flagged'`), which other lines can also end with.
- A finding that comes from the addon's own design (see Rules) is reported, not "fixed".

`ct` comes from the toolkit or plugin install ([setup.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/setup.md)). `ct doctor --tools` shows the toolkit version, Python and LuaJIT. Never point the addon's scripts or CI at a local CheckThat checkout. CI may clone CheckThat at a pinned commit or tag; raise the pin when the contract changes. See [adopting.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/adopting.md) for the CI job layout.

Done means: every command above that applies ran and passed (or its finding is reported as a note allows), every TOC lists the integration file, the stamp matches [Current contract](#current-contract), and the report names each in-game check still owed.

From the addon folder, use `python3 <tools-root>/tools/ui_source.py --prepare era` or `--prepare forever` to verify an existing configured checkout or populate the toolkit cache. For a pinned level 9 comparison, run `ct test --ui-source --client era` or select Forever with `--client forever`. For level 9 plan blocks, add `--ui-source` to `ct offline`. Check `uiSourcePin` for the commit. For all runs with local UI source, check `uiSourceProviders` and `uiSourceErrors` in the confidence report. Zero providers on any configured load limits confidence to PARTIAL. An absent count gives no source coverage evidence. A panel function that throws can leave a scenario passing with PARTIAL confidence. Correct the fixture or the local source dependency before relying on that result. The strict gate rejects these failures.

Use repeatable `--ui-helper NAME` on `ct test` or `ct offline` to require specific Blizzard providers on every load. This implies `--ui-source`. Assert the addon effect separately.

At level 9, register a panel with `RegisterUIPanel` and show it before testing `UpdateUIPanelPositions`. Set the screen size in the character fixture when a test depends on available space. Check both the frame anchor and the slot from `GetUIPanel`. A panel can lose its slot when another panel needs the space.

For a Forever test of Blizzard event routes at level 9, call `GameEvent.InitEvents()` inside the fixture before firing the event. The harness leaves these subscriptions off at startup. Check a handler effect separately from event delivery. A stub or typed default called directly inside the handler appears in the offline report without its event arguments. For a scrolling list, advance the clock through interpolation before checking its final offset.

For level 9 date boundaries, set `player.realmOffsetMinutes` in `ctx.character`. Use `player.serverLocalOffsetSeconds` separately for server-local timestamps. For mirror timers, `startValue` and `startScale` override only the start event payload.

At level 9, advance the fixture clock before inspecting fades or synchronized flashes. For chat completion, send Escape with suggestions open and check that the draft survives. Supply focus and typing events explicitly. For nameplates, reuse the frame with a second unit and check that its display flags change.

At level 9, inspect anchors after a layout change and advance time before checking a smoothed bar. Test flyout closure by hiding the popup. For a cancellable scene, set both `cinematic.scene` and `cinematic.canBeCancelled` to true in the character fixture. Check the resulting state separately from native playback.

At level 9, use `UnitPopupManager:GetMenu("SELF")` and `AssembleMenuEntries` to check menu order. A menu entry can exist even when the client hides it. Verify visibility and protected actions in game.

At level 9, advance the virtual clock for animation callbacks and spell loads. Allow one OnUpdate before the Era spell result. Check exact popup layout and animation timing in game. For an item load failure use unrecorded ID `999999999`. Request both info and load to check the two failure events.

At level 9, send a chat line through the registered filters and check what reaches the frame. Advance one update before checking an opened chat draft. For edit mode and bag settings, assert the saved values and callbacks. Use in-game evidence for final placement, resource animations and live spell recommendations.

At level 9, test a map provider by adding it to a map and asserting the state your callbacks change. Empty client extension points only supply a place to attach code. Check pin ownership and frame levels separately from visual overlap. For spell alerts, change the action slot and check both the active alert type and the old overlay. For help tips, check acknowledgements before and after hiding the target. Confirm actual placement and animation in game.

At level 9, test settings and menus through their callbacks. Check the selected value and menu owner after a response. For sliders, check formatted labels and the first and last interaction events. For scroll lists, register the table builder before setting the provider. Flush the provider and insert a new row to check that released rows stay out of the list. Use a tree provider for `ScrollUtil.AlternateDataValue`. On Forever, fire `GAME_PAD_CONNECTED` without arguments and `INPUT_DEVICE_INTERFACE_TRANSITION` with the new and previous interface types. Use in-game evidence for actual device switching, native layout and persistent bindings.

For item tests at level 9, use `Item:CreateFromItemLocation` to follow a slot. On Forever, use `Item:CreateFromItemGUID` to follow an item through a move. Read the GUID from `C_Item.GetItemGUID` and treat it as opaque. Test links with `SetItemRef` and compare equipped items with `GameTooltip_ShowCompareItem`. Inspect tooltip text and visibility separately from link dispatch.

On Forever, create an `AuraContainer` with `CustomAuraContainerTemplate`. Set its unit, add groups or slots, enable it and advance the clock. Seed `ctx.character` with auras and fire `UNIT_AURA` with the unit and an update table when simulating an update. Count shown buttons separately from allocated frames. A group starts with ten allocated buttons even if it displays one. Verify visual layout and private aura behavior in game.

At level 9, check panel state after `ToggleCharacter`, `ToggleFriendsFrame`, `ToggleQuestLog` and bag actions. Seed equipped bags and quests with `ctx.character`. Check `IsBagOpen(id)` by truthiness because Era returns a frame index or nil and Forever returns a boolean. For gossip selection, set `GossipFrame.gossipOptions = C_GossipInfo.GetOptions()`, show the frame and call `SelectGossipOption(row)` with a one-based display row. Inspect the selected option ID in character state. These checks do not verify native layout or item-button clicks.

On Forever at level 9, `ctx.fire("FRAME_MANAGER_UPDATE_FRAME", Enum.UIFrameType.InterruptTutorial, true)` sets the simulated visibility before listeners run. Use `false` to hide the frame. Visibility starts false for each type. With Blizzard UI source loaded, `ctx.fire("FRAME_MANAGER_UPDATE_ALL")` refreshes registered frames from that state.

At level 9, use `AlertFrame` and its alert systems to test queue limits, priority and frame reuse. Deliver `VARIABLES_LOADED` and `PLAYER_ENTERING_WORLD` if your fixture has not done so. On Forever, call `ctx.advance(0.1)` to render and run the next frame’s callback. An earlier explicit `ctx.fire("FIRST_FRAME_RENDERED")` consumes the automatic notification. Supply the records the alert reads, then inspect the frame from `alertFramePool:EnumerateActive()`. A missing achievement record or setup callback lowers confidence at display time. A queued alert alone does not prove display.

With matching local UI source, test static chat configuration callbacks and combat audio preview timing directly. Forever also supports direct calls to loaded objective tracker modules and game event handlers. Supply required state and dialog definitions. These tests do not establish automatic registration, native rendering, sound or protected behavior.

For popup tests, register an addon dialog with `StaticPopup_AddDefinition`. Use `StaticPopup_CheckQueuedDialogs()` to advance the queue after the previous dialog closes. Advance the fake clock to test timeouts and delayed buttons. Assert the callback result as well as visibility.

On both clients, quest log and questgiver rows can include `rewardSpells={133}` and `rewardSpellInfo={[133]={name="Spark",texture=45,type=Enum.QuestCompleteSpellType.Spell}}`. Use `rewardCurrencies` for currency rows. Set `hasShortExpirationWarning` and `shouldToastCompletion` explicitly to test the corresponding UI. Forever also reads `rewardFavor` and optional `rewardFavorRemaining` for capped reward previews.

Replacing `bags` or `equipment` with `ctx.character` creates new item instances. This clears a pickup from the replaced storage unless the same update supplies a cursor. Use `C_Container.PickupContainerItem` or `PickupInventoryItem` to give the cursor an exact source for `C_Cursor.GetCursorItem()`.

For level 9 buff checks, supply `ctx.character({stats={attributes={{25,30,6,-1}}}})` to set the first stat, effective value, bonus and penalty. A single number still sets an unmodified stat.

Level 9 directional targeting requires `ctx.character` input with `targetConeAngle` and candidate `targetBearing` values in radians. Selection on finish and nearest-unit ranking are simulator assumptions. Native priority and timing are unverified.

At level 9, `hooksecurefunc` raises an error before it replaces a client function marked `SecureHooksAllowed=false` on the matching build. For example, both clients forbid hooks on `Mixin`. An addon's own table can still define and hook a method with that name. A successful offline hook does not establish live permission.

At level 9, `ct verify-addon` checks for blocked actions, retained frozen table changes and disallowed secret keys before each reload and at test completion. These violations and secure callback errors fail verification for both named tests and plan offline blocks, even with `failOnError=false`. Ordinary tests keep their assertion result and report a named warning with LOW confidence on that client. Call `ctx.assertClean()` while the affected tables are still reachable.

Level 9 rejects `rawset` with a secret key on tables marked `DisallowSecretKeys`. It also checks for retained secret keys on tables marked `DisallowSecretKeys` at `ctx.assertClean()`, including with `allowTaint=true`. Keep Era’s `SetTableSecurityOption` and Forever’s `settablesecurity` defaulted. Native access restrictions need live evidence.

Level 9 tracks frozen table identity and blocks explicit raw writes, metatable replacement, insert, remove and sort on frozen tables. `ctx.assertClean()` compares shallow contents and metatable identity even with `allowTaint=true`. Weak snapshots allow collection. Level 9 rejects new keys immediately on frozen plain tables. Collected entries and restored changes to existing keys can escape detection. Level 9 rejects freezing known shared client tables. Keep `table.freeze` unresolved for existing keys, tables with their own metatables and general cross-addon ownership.

At level 9, `ctx.assertClean()` reports insecure calls to `SetMoveEnabled`, `SetTurnEnabled`, `Stuck` and `PortGraveyard` even outside combat. Allowing taint does not suppress blocked actions. Secure execution effects remain unresolved.

Level 9 consumes each true `ctx.state` limitedInput allowance once per supplied map. Explicit false or spent allowances block addon attempts for `ctx.assertClean()`. A click consumes MouseDown and MouseUp together. Missing allowances, unsupported arguments and simulated secure calls stay unresolved. No mouse input is sent.

Forever level 9 accepts independent optional booleans `isFastLogin`, `isFindingMatch` and `isInPrematch` in `ctx.state` under `wowLabsParty`. They do not enable a mode or imply queue membership.

Forever level 9 accepts `ctx.state` with `progression.remixArtifact`. Supply `slots`, `appearances` and an optional `current` selection. Clearing the selection preserves the two catalogs. The fixture does not enable a game mode.

Both builds accept `ctx.state` with `adventureMap.followerTypeID` or an `archaeologySurvey` outcome. On Era, switching `archaeologyOpen` from true to false notifies listeners. Era supplies no map or research functions.

On Forever, seed offers with `ctx.character({questgiver={available={{id=7, title="Scout", adventure=true, normalizedX=.2, normalizedY=.5}}}})`. Add `zoneChoice=true` for a zone choice. Use `ctx.state({adventureMap={mapID=91, insets={{mapID=17, detailTiles={71,84}}}}, adventureJournal={canBeShown=true, pages={{{title="Scout", action="AJ_QUEST_LOG_OPEN", questID=7, uiMapID=9}}}}})`. Map inset and tile indices start at one. The journal page offset starts at zero. Supply up to three suggestions per page in the desired order.

Both clients expose the trial boost query flag in `ctx.state().characterServices.trialBoostResultRequested` and read `GetFlexRaidDungeonInfo(index)` from `lfg.flexRaids`. Forever accepts `characterServices.upgradeTiers`. Era accepts `account.suppressedProducts` and quest `rewardArenaPoints`. Era countdown queries record `worldCountdownRequest` only.

For legacy catalog reads on either client, supply `lfg.scenarioChoiceOrder`, `lfg.randomScenarios` or `lfg.flexRaids` as lists of IDs in `lfg.dungeons`. Optional `bestScenarioChoice` and `bestFlexRaidChoice` must belong to their respective random and flex lists. Missing lists keep the calls unresolved. No queue or panel activation follows.

On Era, supply `lfg.selected` as a map of category IDs to ordered lists of distinct known dungeon IDs for pending selections. An empty map opts in. The disabled finder queues stay disabled.

For Era dungeon catalog tests, opt in with `lfg.catalogDetails=true` in `ctx.character`. Supply dungeon IDs in `lfg.dungeons`, ordered pools, encounters, reward items and optional reward caps as needed. Absent opt-in keeps these reads unresolved. The fixture leaves queue access disabled.

Use `ctx.character({lfg={dungeons={[11]={groupID=-7}}, choices={}, collapsed={}}})` for local finder preference tests. Era requires the explicit choice or collapse map for its matching calls. Queue access stays disabled.

An Era fixture with `player.faction="Neutral"` and `player.canSelectFaction=true` records the requested faction ID in `player.factionRequest`. Test the response separately. Forever applies the chosen result immediately for an eligible neutral Pandaren.

On Era, use consecutive `ctx.character` snapshots for changes in `player.honor`, an eligible neutral player's faction, or complete `location.canGlide` and `location.gliding` pairs. These listener fixtures add no access to the underlying features.

For level 9 event tests, supply consecutive `ctx.character` snapshots. Era compares `traits.glyphSlots` maps of slot to spell ID and accepts a separate `traits.glyphUseSpellID`. Both clients compare `player.runes[i].type` and `.ready`. Only Era exposes `GetRuneType`.

At level 9, `ctx.state({colorOverrides={[Enum.ColorOverride.ItemQualityPoor]={0,1,0}}})` replaces the RGB map and reports changed keys on both clients. Pass `colorOverrides=false` for a single reset of a nonempty map. Only Forever exposes `C_ColorOverrides`.

At level 9, inspect the second return from `Settings.RegisterVerticalLayoutCategory` with `layout:GetInitializers()`. Register the category before opening it. Check `ctx.state().settingsPanel.category` and `.element` after `Settings.OpenToCategory(id, element)`. The request is observable even if the category is unknown. A request alone does not prove the page appeared. Incomplete slider and dropdown fixtures can still return initializers with lower confidence.

A hook can fire on an empty target. Direct calls to that target lower confidence until an implementation supplies behavior. For dressing room tests, set the item's `transmog.base.appearanceID` and link it to a source such as `ctx.state({transmog={sources={[87]={itemID=817711, visualID=17, slotID=1}}}})`. Supply compact frame regions and callbacks to check layout. For managed bars on Era, supply `systemInfo={isInDefaultPosition=true}` on bars that use the default placement. These checks do not establish native rendering.

For channel membership tests, use `ctx.character({channels={}})` to specify an empty list. Without a fixture, `C_ChatInfo.GetNumActiveChannels` and `C_ChatInfo.GetGeneralChannelLocalID` use chosen defaults. The display list may contain headers and inactive rows. For example, `ctx.character({channels={{name="General", zoneChannelID=1}, display={{name="World", header=true}, "General"}}})` puts local channel 1 at display index 2. Read the fourth result of `GetChannelDisplayInfo` for the local ID. Supply the display index to `C_ChatInfo.GetChannelRosterInfo`. Unlisted joined channels follow the specified rows.

Use `ctx.state({voice={enabled=false, connected=false}})` to exercise unavailable voice service. Login and connection are separate. With pinned Era UI source, provide `voice.commandStrings={leave="depart",syntax="Voice usage"}` to exercise `SlashCmdList.VOICECHAT` directly without adding a chat alias. To test a specific group finder configuration, supply the complete `lfg.enabled` table through `ctx.character`. A visible raid list does not imply raid membership. Specify `gameRules.modes` through `ctx.state` for indexed game mode queries.

For flyout enumeration, use `ctx.character({flyouts={[20]={name="Travel", textureID=123, slots={42}}}})`. Link a spellbook entry with `flyoutID=20`. An empty table means zero flyouts. Reset with `flyouts=false` to restore the idle count. Forever's measured count of 19 does not provide individual IDs.

For Forever map pins use `ctx.state({invasions={[44]={uiMapID=9, name="Siege", atlasName="pin", x=.25, y=.75, expires=GetTime()+61}}})`. Advancing the clock past expiry removes the pin from queries.

Pet orders use `ctx.character({pet={name="Cat", petNumber=10, canRename=true, canAbandon=true}})`. Use `ctx.state({stable={atMaster=true, slots=1, costs={15,10}, [2]={name="Wolf", petNumber=20}}})` for stable actions. The active slot is 1. Prices are in copper. Give mirrored records the same pet number.

Use `pet.actions={{name="PET_ACTION_ATTACK"},{name="Bite",spellID=777001,castTime=1500,harmful=true}}` with a hostile target. Pet spell cast times use milliseconds. Supply `cooldowns.petactions[slot]` in seconds. A timed cast accepts `castResult` with `unit="pet"`. For autocast, set `autoCastAllowed=true` and map an action bar slot with `petSlot`. The simulator tracks slot state and events. Confirm protected input and timing in game.

At level 9, `ContinuableContainer` can invoke the completion callback before `ContinueOnLoad` returns. Test both cached and queued items. Cancellation suppresses the callback on both clients. Era can retain its outstanding count after cancellation. The captured Era surface lacks `NUM_TOTAL_BAG_FRAMES`, `Item.CreateFromItemGUID` and `C_CurrencyInfo.GetCurrencyIDFromLink`. Shared UI helpers that require them can fail. A test supplying one of these dependencies only verifies the code that runs after that dependency is available.

At level 9 on Forever, use `player.spellConfirmations={{spellID=41,confirmType=0,text="Enter?",duration=12}}` for pending prompts. Supply a dense list with distinct positive integer spell IDs, nonnegative integer confirmation types and string text. Optional duration is in seconds. Replies and expiry remove prompts from subsequent snapshots. Set `player.summon.canTeleport=false` to block acceptance during an offer. It defaults to true during the offer.

At level 9, check dependency and load-on-demand saved variables at each owner’s `ADDON_LOADED`. Test a reload with the optional addon closed before opening it again. Check the load result even when an addon exists. A stock addon can return `WRONG_GAME_TYPE`.

For spell tooltips, put `tooltip` lines on the spell row in `ctx.character` under `spellbook.tabs[i].spells[j]`. Check title and detail lines separately.

At level 9, `ctx.reload()` preserves saved sets, edit mode layouts and running map timers. A character switch shares account settings and layouts marked `Enum.EditModeLayoutType.Account`. Layouts marked `Enum.EditModeLayoutType.Character` stay with their owner. A new test group starts with fresh stores.

On Forever, pass `fogOfWar={fogOfWarID=7,backgroundAtlas="Base",maskAtlas="Mask",maskScalar=2}` on `ctx.character` location maps such as `location.maps[21]`. A fog ID must have the same values on each map. Mark a point in `pois` with `isEvent=true` or `isDragonridingRace=true` and its numeric `areaPoiID` to include it in the corresponding map list.

For timed map points, pass `location.maps[mapID].pois={{areaPoiID=8,timerSeconds=120}}` in `ctx.character`. Supply `isTimed=true` without a countdown to simulate a missing server reading. Forever also accepts `hideTimerInTooltip=true`. Replacing the location or quest fixture clears the matching Forever map cache.

For Forever quest maps, supply optional records in the `quests` table of `ctx.character`. For example, `availableCampaigns={77}, campaigns={[77]={chapterIDs={81},currentChapterID=81,info={name="Trail"}}}, chapters={[81]={questIDs={501},complete=false}}, questLines={{mapID=1411,info={questID=501,questLineID=81,questName="Trail"}}}`. A quest row can refer to `campaignID=77`. A quest line accepts `classification` from `Enum.QuestClassification` and the flags `available`, `forceVisible` and `ignoreAccountCompleted`. To link a quest to a hub, put `hub={quests={501},pois={7}}` on a POI in `location.maps[1411].pois`. Allow a timer turn for a requested quest line update.

For a second resource, set `powerByType={[10]={power=2,maxPower=8}}` on the player or another unit in the character fixture. Type 10 is alternate power. The primary type still reads `power` and `maxPower` directly on the unit. Each secondary entry needs a nonnegative integer key and finite values with `power <= maxPower` and `maxPower >= 0`.

Use `player.summon={timeLeft=5, reason=1, areaName="Hall", summoner="Friend"}` in a character fixture for a pending summon. To offer a resurrection to a dead player or ghost, use `player.resurrectOffer={name="Guide",timer=true,sickness=false}`. The name must contain a non-space character. Both flags are optional booleans. For a dead player, set `player.selfResurrectOptions` to a list of records with `optionType`, `id`, `canUse` and optional `health`. Put graveyard records in `location.maps[mapID].graveyards` and the release point in `location.deathRelease`.

For an area healer, set `player={ghost=true,areaSpiritHealTime=8}` in `ctx.character`. Call `AcceptAreaSpiritHeal()` before the deadline, then advance the clock to the wave. At zero seconds the simulated wave no longer accepts new requests. Cancellation or replacement of the player fixture invalidates pending healing. Set `player.resSicknessDuration` to display text such as `"5 minutes"`. To enable leaving the zone, supply `location.hearthDestination={zone="Inn"}` or a destination location with a map ID. The simulation blocks this action if resurrection is forbidden.

Use `ctx.state({duel={name="Scout"}})` for an incoming invitation and `ctx.state({duel=false})` to end it. An outgoing request waits for explicit scenario input. Logout and quit requests exercise the dialogs without ending the offline session.

For mail attachments, open the send tab, pick up an unbound bag item and call `ClickSendMailItemButton(slot)`. Omit the slot to use the first free one. A second argument of `true` returns an attachment to a general bag. Clearing a draft keeps all staged items in place if there is insufficient room to return them together.

For a dead player, set `player.releaseTime` in seconds to count down the release timer. Omit it for an untimed release. Set `player.noReleaseDuration` in seconds or `player.noReleaseUntilCancelled=true` to block release. Both timers use `ctx.advance`. Set `player.cannotBeResurrected=true` to block revival. A seeded `location.corpse` counts as reachable after its recovery delay.

Use `ctx.character({trade={request="Visitor"}})` for an incoming trade. Use `trade={}` for an open window. Supply `playerItems`, `targetItems`, `playerMoney`, `targetMoney`, `offerChanged` and `targetAccepted` as needed. Bag offers retain the original item. Acceptance checks the current slot and does not simulate server settlement.

For achievement comparisons, supply `target.guid` and `achievements.comparisons.target[id]` with `completed`, `month`, `day` and `year`. Set points on `achievements[id]`. Advance one frame after selecting the unit to observe the inspection event.

At level 9, set `pvpInactive`, `unconscious`, `controlling` or `worldLootObject` on a unit record to exercise its UI state. Each flag defaults to false. Set `vehicle=true` with `vehicleHidesPet` or `targetsVehicleInRaidUI` to exercise vehicle display choices. Use `ctx.character({pet={name="Cat",usesPetFrame=true},nameplates={{name="Guard",behindCamera=true}}})` for a pet frame and a plate behind the camera. Camera queries use the plate token, such as `nameplate1`.

For a level 9 vehicle entry callback, set `player.vehicle=true` and `player.controllingVehicle` or supply seats. Add `player.vehicleEntry={showVehicleFrame=true,vehicleGUID="Vehicle-1",mayChooseExit=true,hasPitch=false,vehicleUIIndicatorID=0}`. Omit the indicator ID when `player.vehicleIndicator` supplies it. The boolean alone still sets vehicle state without an entry callback.

For virtual seat changes, set `player.vehicle=true` and give `player.seats` an ordered list. Set the current seat’s `occupantName` to the player name. Set `canSwitchSeats=true` on the current and empty destination seats. Use `controlType="Root"` for the driver and `"None"` for a passenger. Only other occupants with `ejectable=true` can be removed. For the optional indicator, use `player.vehicleIndicator={id=8,texture=123,positions={{seat=2,x=.25,y=.5}}}`. Positions use seat indices starting at 1 and coordinates from zero to one. Era exposes the simulated calls without the Forever indicator frame.

For movie status, use `ctx.character({cinematic={movies={[1]={total=100,downloaded=25,summary="Intro",playable=true}}}})`. Optional flags include `isLocal`, `readable` and `inProgress`. Preloading and cancellation change the progress flag. Supply byte counts explicitly. Starting and finishing a movie changes the current summary independently of opening cinematics and scenes.

For account identity, pair `guid` with `bnetAccountID` in `social.self` or a `social.bnet` entry. Put character GUIDs in `social.self.games[].playerGuid` to identify other characters on the same account. The simulation uses explicit links and the current player GUID.

For buff cancellation, the index refers to the filtered player aura list. A harmful aura or one with `cancelable=false` stays in place. For stances, `player.form` takes precedence over `active` on a `player.forms` row. Casting respects `castable=false` and spell cooldowns.

For a level 9 power bar timer, use `ctx.character({auras={player={{name="Heat",instanceID=7,powerBarID=82,duration=5,expires=GetTime()+5}}}})`. Supply positive integer IDs and positive seconds. The aura instance ID defaults to the generated ID and must be unique among the unit’s timers. Active timers follow aura order from index 1. Use `ctx.advance(5)` to expire the timer and its aura. An aura without `powerBarID` keeps its existing behavior.

For dynamic difficulty tests, set `instance.isDynamic=true` and supply the current `instance.instanceID`, `type`, `difficultyID` and allowed `difficulties` through `ctx.character`. Set `difficultyCooldownUntil` to a future `GetTime()` value to test a pending cooldown. The model checks the active map and group leadership.

On both clients, seed a timed totem with `start=GetTime()` and a positive `duration` in seconds. Set `cannotDismiss=true` to prevent early dismissal. Advancing the virtual clock to expiration removes the totem even when dismissal is disabled. Replacing the player publishes `PLAYER_TOTEM_UPDATE` for each old or new slot in slot order.

For a Forever cooldown viewer test, supply a totem with `ctx.character({player={totemSlots=1,totems={{name="Ward",start=GetTime(),duration=10,modRate=1,spellID=51}}}})`. The last two fields populate the sixth and seventh results of `GetTotemInfo`. Omit both for the original five results. Advance the frame or invalidate the viewer cache before checking a same-frame change.

For level 9 spell diminishing returns, supply `ctx.state({spellDiminish={supported=true,categories={{category=0,name="Root",icon=123,rulesets={[2]=true}}}}})`. Category order follows the list. Ruleset 1 is PvE and 2 is PvP. Use `{supported=false}` for a known unsupported system. Use `ctx.state({spellDiminish=false})` to clear the fixture. Reads without a fixture lower confidence. Only Forever has the status tray.

A true return from `SecureActionButton_OnClick` means the handler accepted the input phase. Native actions and secure snippet strings require in-game evidence. Keep protected actions on real player input.

Use `ctx.state({ping={available=true, cooldownMs=500}})` for a ping cooldown on Forever. Override `options` and `kits` when testing wheel visuals. On Forever, `ctx.state({mentorship={status=Enum.PlayerMentorshipStatus.Mentor, restricted=false}, instanceLeaver=false})` controls local status. Use `consideredNewcomer` for visibility and `byGUID` for other players.

At level 9, `ctx.click` checks `RegisterForMouse` separately for down and up. `RegisterForClicks` controls click handlers. A button listed in `SetPassThroughButtons` skips the target entirely. Explicitly test any underlying frame separately.

To test edit history, set `historyLines` in addon XML or call `SetHistoryLines`. Add entries with `AddHistoryLine`, enable keyboard input and focus the edit box. Use `ctx.key(box, "UP")` and `ctx.key(box, "DOWN")` to inspect recalled text. When Alt mode is on, use `ctx.modifier("alt", true)` and release it after the test. `ClearHistory` keeps the capacity.

For guild bank tests, set `guild.bank.money` and `withdrawLimit` in copper. A negative limit is unlimited. Set `canRepair`, `canWithdraw` and `canEditTabInfo` independently. Tab rows accept `text`, `canUpdateText`, `filtered`, `remainingWithdrawals` and `transactions`. A transaction includes `type`, `name`, `itemLink`, `count`, `tab1`, `tab2` and optional `year`, `month`, `day`, `hour`. Bank `moneyTransactions` use `amount` in place of item and tab fields. Forever `guild.rename` deadlines use `GetTime()`. Advance the clock after a rename request.

Achievement records in `ctx.character({achievements={...}})` accept `eligible`, `nextAchievementID`, `previousAchievementID`, `statistic`, `skip`, `guildRepLevel` and `guildMembers`. Category rows use `isStatistic` and `isGuild`. Use `comparisons[unit][id].statistic` for a comparison. Forever contributor lists load on the next tick unless `guildMembersLoaded` is true.

Use `ctx.character({guildInvitation={inviter="Officer",guild={name="Guild"}}})` for a pending guild invitation. Accepting it installs the nested guild fixture. Set `guildInvitation=false` to cancel it. Use `guild.tradeSkills` with `tradeskill.guildEnabled=true` for guild recipe rows. On Forever, the guild leader buys the next tab from guild funds at `guild.bank.tabCost`. Set `guild.bank.tabCosts[index]` to supply later prices by tab number.

A nearby eligible target accepts `InitiateTrade("target")` immediately offline. For a pending incoming offer, use a trade fixture with `request="Visitor"`. Level 9 finder checks use `lfg.roleCheck`, `lfg.readyCheck`, `lfg.pvpRoles` (tank, healer, damage) and `lfg.bootProposal` (targetName, totalVotes, bootVotes, reason, expiration). Set `expiration`, `lfg.deserterExpiration` and `lfg.randomCooldownExpiration` in seconds on the `GetTime()` clock. A local vote does not decide the group's result.

Level 9 guild fixtures use `ctx.character({guild={rankIndex=0, ranks={"Leader","Member"}, bank={tabCost=5000, tabs={{name="Trade"}}, rankPermissions={[2]={goldLimit=7, tabs={{canView=true, canDeposit=true, canUpdateText=false, numWithdrawals=3}}}}}}})`. Member rank indices start at zero. Control and tab indices start at one. Supply the next tab price in copper when testing purchases. For Forever play settings, `guild.preferred` supplies `loaded`, `canChangeLocale`, `canChangeDatacenterLocality`, `preferredLocaleID`, `preferredDatacenterLocalityID`, `lastPreferredLocaleChangeDate`, `lastPreferredDatacenterLocalityChangeDate` and `changeCooldownDays`. Use `ctx.state({account={preferredPlay={localeIDs={1},localeNames={"English"},datacenterLocalityIDs={2},datacenterLocalityNames={"West"}}}})` for synthetic menu choices.

At level 9, use `ctx.character({lockouts={boot=60, pending={duration=30, extending=true, encounters={{name="Guard", killed=true}, {name="Chief"}}}}})` for instance prompts. Both timers count down in seconds from the fixture change. The pending lock is separate from saved instances. Optional encounter fields are `texture` (string), `killed` and `ineligible` (booleans). Use `StaticPopup_Show("INSTANCE_BOOT")` or `StaticPopup_Show("INSTANCE_LOCK", nil, nil, {enforceTime=true})` to test the dialog directly. A reply ends the pending lock. Expiry sends no reply. These tests cannot establish that the server saved a lockout.

Level 9 availability fixtures use `ctx.state({flags={canUseEquipmentSets=true, guildBankEnabled=true}})`. Set `ctx.character({lockouts={extendSupported=true, extendEnabled=true, redirects={[50]={[3]=4}}}})` to redirect difficulty 3 to 4 on map 50. For aura tests supply `casterGUID`, `cancelable` and `expires` on aura rows and `linkedSpellIDs` or `bigDefensive` on spellbook entries.

Use `ctx.state({eventScheduler={response={scheduled={}}, throttle=5}})` on Forever and advance one frame after a request. An empty list means data arrived. Omit the response to simulate unavailable data. For warning previews set `encounterWarnings.available` and supply `severities` by ID with `color`, `soundKitID` and `preview`. For display tests set `video.notchPresent` and supply `notchLeft` and `notchRight` safe regions. The `NotchedDisplayMode` setting controls avoidance independently.

Level 9 mailbox fixtures use `ctx.character({mail={checkInterval=5, {money=100, items={[2]=2589}}}})`. A supplied mailbox opens unless `open=false`. The refresh interval is in seconds and defaults to zero. Set `codEnabled` on the mailbox and `canDelete`, `canComplain`, `isGM` or `craftingOrder` on a row. With delayed server responses, check `C_Mail.IsCommandPending()` before and after `ctx.settle()`. A replacement inbox invalidates old claims. Bulk retrieval skips COD and GM mail and preserves all attachments if the batch cannot fit.

Use `ctx.character` with `talents.initialized`, `talents.canUseSpecUI`, `traits.pvpTalentSlots`, `target.pvpTalents` and `pet.specializations` to distinguish availability, selection and inspection. A faction can supply `accountWide`, `active`, `legacy`, `paragon.rewardQuestID` and a `major` record with `levels`, `rewards` and `totalReputation` by level.

On Forever, supply `ctx.state` with `contentTracking.entries[kind][id]` for named destinations and optional waypoints. The per-type `limit` controls tracked membership. Test the selected navigation target separately. Explicit routes cover one step.

Level 9 starts with outgoing addon messages restricted, as on the two sampled realms. To test a successful send, set `ctx.state({chat={addonRestricted=false}})` before the call. Set `ctx.state({flags={chatLockdown=true}})` to model a temporary lockdown independently. Blocked sends leave `ctx.addonSent()` unchanged. No message leaves the simulator. The failure code is inferred. Check the real client before depending on that code.

Use `ctx.state({uiWidgets={setIDs={TopCenter=44}}})` to override a widget set. Unspecified anchors keep the measured IDs. `EventUtil.ContinueOnVariablesLoaded` runs queued callbacks at `VARIABLES_LOADED` before login. Tests that construct an already logged-in client can expect immediate callbacks.

Level 9 supports virtual index ranges and tree providers without a local UI checkout. Pass an explicit boolean to tree size and lookup methods. Use `true` to skip descendants of collapsed nodes. Item buttons, edit boxes and region helpers expose simulated widget state. To model the Forever General channel, supply `ctx.character({channels={{name="General", zoneChannelID=1}}})`. An empty channel list has no local General index.

Level 9 uses the existing chat windows and channels for dock and subscription changes. Use `ctx.character({quests=...})` for Era watch lines and Forever quest details. Set button attributes and modifiers to test unit resolution. Slot and spell fixtures drive cooldown displays. These checks cover state changes. Screen layout and protected actions still require the client.

Level 9 `ctx.state` accepts `tokenMarket.listings`, `blackMarket.items`, `questChoice.options` and `scenario.steps[stepID]`. Use `ctx.character` with `gossip.options`, `widgets[optionID]` inside gossip and `location.maps[mapID].gossipPoi` for dialogue and map queries.

At level 9, `C_SettingsUtil.NotifySettingsLoaded()` sends `SETTINGS_LOADED` before returning. `OpenSettingsPanel` sends `SETTINGS_PANEL_OPEN` with the category and element, including nil positions.

Use `ctx.state({scriptedAnimations={{id=9201,visual=100,trajectory=Enum.ScriptedAnimationTrajectory.Straight}}})` to test effect lookup. Each row needs a distinct positive integer ID and a trajectory. Optional `startBehavior` and `finishBehavior` use `Enum.ScriptedAnimationBehavior`. Supply the fields the consumer reads. Clear with `ctx.state({scriptedAnimations=false})`. Only Forever sends `SCRIPTED_ANIMATIONS_UPDATE`. When using Blizzard UI source, call `ScriptedAnimationEffectsUtil.ReloadDB()` to refresh the UI cache if its event handler is inactive. The harness does not render effects.

Level 9 `ctx.character` fixtures support these interactions on Era and Forever.

- Give an unbound bag item `bindType=Enum.ItemBind.OnEquip` to test named equipment confirmation. Accept or cancel by destination slot. Replacing the source item invalidates acceptance.
- Use [encounter fixtures](addon-tests.md) for start and end callbacks and `encounters.bosses` for slot changes. Supply stable GUIDs for target, focus, mouseover, pet or target-of-target updates to exercise connection, PvP, faction and classification changes.
- Set `threatByMob[guid]` on a unit with `status`, `tanking`, `scaledPct`, `rawPct`, `value`, `leadStatus`, `leading` and `percentageOfLead` as needed. Supply the lead values directly. A nonleader reports lead status 3. Changed rows notify visible mobs. Status transitions notify the actor.
- Set `social.friendsOfFriends[accountID]={{friendID=31,accountName="Ada",isMutual=true}}`. After requesting, call `ctx.advance(0)` to deliver the response. An empty list succeeds. An absent account gives no response.
- Set `location.maps[id].taxiTexture` to a file ID for the active `location.taxiMapID`. Benchmark mode persists when the map closes.
- Supply `player.race`, `player.raceID` and `player.faction` together for faction queries. Other races return nil.

Level 9 records Era bid intent in `ctx.state().auctions.bidRequest` while the auction house is open. Assert the visible row and copper amount. A recorded attempt proves neither hardware authorization nor purchase.

Era auction browse sorting precedes page selection. After requesting owner or bidder rows, use `ctx.advance(0)` to publish that page. Native tie ordering is unverified.

On Forever, set `social.displayRaidRoles` and `social.displayStoryModeTooltip` in `ctx.character`. Set `requestSuccessful=true` on a social group for a successful Quick Join request. Inspect `lastJoinRequest` and `lastToastPriority` on that group. No membership change follows.

At level 9, use `ctx.state({scenario={displayInfo={themeColor={r=0.2,g=0.5,b=1},startSoundKitID=42}}})` on either client. Forever also accepts `scenario.iconsByMap[mapID]` lists with `x`, `y`, `atlas` and `description`. An empty list differs from a missing map.

Forever `ctx.character` fixtures support these tracker and conversation fields.

- Set `isTask` or `isWorldQuest` on quest rows. Use `inArea` independently of `mapID` and `timeLeft`. Supply `widgetSets` keyed by `Enum.MapIconUIWidgetSetType` with positive set IDs on logged quests or available adventures. Set `questgiver.available` row flags `adventure` or `fromAreaTrigger` to identify the dialog source.
- Set `interaction.waitingForResponse=true` or `interaction.expiresAt=GetTime()+6` with a player choice to retain it when hidden. The latter supplies a six-second countdown.
- Set `talkingHead.animKit`, `animIntro`, `animLoop` and `duration` for the animation tuple. Ignoring the current line suppresses it until a replacement arrives.

Use `ctx.character({location={minimap={externalEvent={hasURL=true,isNew=true,canShow=true,launchResult=false}}}})` to test the event button. A launch records `launchRequested=true` on the event without opening a browser. Forever supports `canShow` and sends a result only when `launchResult` is present. No URL is needed.

On Forever, set `lootInteraction=true` on a unit to offer a loot interaction. This flag is independent of loot ownership. `C_LootFrame.TryAutoLoot()` processes the current loot window. Use `relic` and `decor` on bag items for overlays and `matchesSpellItemCondition` for a live item location.

At level 9, use `ctx.character` to set `hasLoot` and `canLoot` on a unit, `player.allowLowLevelRaid` for the raid preference and `resettable=true` on individual `lockouts.instances` rows. Reset preserves raids, locked saves and extended saves.

Both clients accept `pvp.options` and `pvp.rewardsAvailable` for deferred PvP responses. On Era, inspect `pvp.arenaJoinRequest.teamIndex` after a configured team request and `pvp.skirmishRequest.asGroup` for skirmishes. Rated battleground requests use `pvp.ratedQueueRequest` on either client. Treat requests and response timing as chosen behavior. Supply queues separately.

Both clients accept `talents.legacyActions={learnResult=true}` in `ctx.character` for ordered pickup, removal and batch learning requests. Inspect `legacyActions.requests` on the resulting talent state. Supply any changed ranks and cursor state separately. Forever also traces `RemovePvpTalent(id)` and records eligible `JoinArena()` calls in `pvp.ratedQueueRequest`. Both clients record atlas debug requests in `ctx.character().atlasMemberRequest`. Reload clears these traces.

On both clients, set a quest's `specialItem={id=9,cooldown=30}` to start a 30-second item cooldown on use. Set `inRange=false` on the item to block use. On Forever, supply `ctx.state({lootHistory={encounterInfos={{encounterID=99,encounterName="Hall",startTime=0,duration=30}},encounters={[99]={{lootListKey=1}}}}})` for encounter queries. The fixture controls encounter order and the fake clock supplies loot history time.

Forever's level 9 `C_Intl` model supports common decimal, integer, percent and plural cases in `en_US`, `en_GB`, `de_DE` and `fr_FR`. Currency formatting and parsing cover USD, EUR, GBP and JPY. Use `C_Intl.CreateLocaleContext("de_DE")` to select independent rules. Context methods cover the modeled number and text operations. String comparison requires the active locale. Test dates, other currencies, complex graphemes and exact native rounding in game when they matter. English case conversion and character counts cover a Latin subset. Title casing and search use ASCII letters. Unsupported requests can record a fallback.

Set `ctx.state({locale={active="deDE", os="enUS", europeanNumbers=true}})` to check locale-dependent behavior. `locale.available` lists rows with `localeId`, `localeName` and optional `restricted`. On Forever, `locale.intl` overrides the derived ICU locale name. The active locale stays independent of a pending text locale change. Set `nativeRealmID`, `selectedRealmName` and `alternativeDefaultLanguageID` on `ctx.character`'s player. Supply a matching entry in `player.languages` for the alternate language.

For level checks, set `player.minimumExpansion`, `player.maximumExpansion`, `player.expansionLevelCaps[expansionID]` and `player.levelFeatures[level]` (a list of spell IDs). The first matching expansion cap determines the simulated expansion for a level. Forever also reads `player.seasonDisplayExpansion`.

At level 9, `C_XMLUtil.GetTemplates()` returns fresh name and type rows from the selected client census and current addon templates. The runner sorts them by name for repeatable checks. A template name alone does not establish that the runner can render its contents.

Set `pet.expiresAt` in `ctx.character` to a deadline in `GetTime()` seconds. The simulated `GetPetTimeRemaining()` reports milliseconds, floors the remaining duration at zero and returns nil for pets without timers. Unit fixtures accept `battlePetSpeciesID`, `otherPlayersBattlePet` and `canPetBattle`. The eligibility query requires two distinct units with `canPetBattle=true`. It does not start a battle.

Use `ctx.state({video={...}})` for a simulated hardware profile. Set `graphicsAPIs`, `currentGraphicsAPI`, `renderScaleMin`, `renderScaleMax`, `fxaa`, `cmaa`, `cmaa2`, `msaa` and `capabilities` for backend and quality checks. Use `recommendedGraphicsQuality` for automatic selection. Supply `graphicsPresets[cvar][quality]`, `graphicsErrors[cvar][value]` and `graphicsSettingErrors[cvar][value]` for specific presets or unsupported values. The simulated window mode follows `gxMaximize`.

Use `video.dpiScale` for the display density multiplier. It defaults to 1. Set `name` and `primary` on numbered `video.monitors` rows. The graphics menu reserves the first entry for automatic selection. Pass monitor ID plus one to `GetMonitorName` and the monitor ID to window mode queries. An explicit row at ID 0 still takes precedence for automatic selection.

Set `video.monitors`, `textures.atlases`, `textures.files` and `photoSharing` through `ctx.state`. Use synthetic asset names and authorization responses. Recorded atlas rows take precedence over fixtures. Set an unrecorded name to `false` in `textures.atlases` to simulate a missing atlas.

Level 9 `ctx.state` accepts `accountStore` and `perks` for local checkout and refund tests. Supply `dyes.colors` for swatches and `modelInfo.scenes`, `actors`, `cameras` and `displays` for scene queries. For `GetUICameraInfo`, set `modelInfo.uiCameras[id]` to a record with `posX`, `posY`, `posZ`, `lookAtX`, `lookAtY`, `lookAtZ`, `animID`, `animVariation`, `animFrame` and `useModelCenter`. An unknown ID uses a reported default. Native camera transforms and rendered views still need client evidence. Use `ctx.character` with `journal.tiers[].instances`, `journal.sections`, `journal.entrances` and `stats.armorConstants` for journal and armor data.

Level 9 `ctx.state` accepts `bank` with `open` and per-bank offers, tabs and limits. On Forever, supply `bags[Enum.BagIndex.CharacterBankTab_1].bankFlagSlot` in `ctx.character` to select the callback slot for a bank flag change. Character bag items accept `purchase` with `money`, `refundSeconds`, `items` and `currencies`. Supply `engravings.runes` for rune filters and `ctx.character` with `traits.profSpecs` for profession lines, tabs, paths and perks.

Use `ctx.state` with `report.categories`, `chat.reportable`, `social` and `flags.scriptsDisallowedForBeta` for restrictions. Addon table tests use the target TOC's `AllowAddOnTableAccess` value. A value of 1 exposes that addon's current namespace after its load starts, except for Blizzard addons.

Level 9 character items accept `socketTypes`, `gems` and `upgrade.upgradeLevelInfos`. The first upgrade row describes the current item. Later rows supply increments and costs. Set `ctx.state` with `itemUpgrade.watermarks[slot]` for character and account limits.

Use `ctx.character` with `actionbars[slot]`, `pet.actions[slot].actionID`, `bindings.list[].context` and `bindings.activeContexts` for contextual action queries. Set `location.maps[id]` and `location.minimap` for map queries and `ctx.state` with `tracking` for minimap filters.

Level 9 `ctx.state` accepts `combatLog.entries` as chronological event tuples. Supply `n` for trailing nil positions and `age` in seconds. Use `retention` for expiry and `limit` for display. Each injected unfiltered combat event adds a history entry.

Use `account.allies.rows`, `account.raf` and `questSession` for social and party sync fixtures. Supply `ctx.character` with `lfg.dungeons[id]`, `eligibility` and `locks` for group finder queries.

On either client, use `ctx.character({lfg={classRoles={PRIEST={healer=true,damage=true}},showSetRole=true,softRoles=false}})` to test role menus. Set `tank`, `healer` and `damage` per class token. Omitted flags are false. Missing units and unspecified classes return no roles. Set `softRoles=true` to allow choices outside the suggestions. Both menu flags default to false. Group permissions still apply. Listing roles and queue choices stay separate.

In level 9 `ctx.character`, set `stats.effectiveAttackPower` to five values (main hand, off hand, ranged, base melee, base ranged). Set `stats.weaponAttackPower` on the player or a unit to the first three types. Use `stats.critByStat[index][value]` for exact samples. Set `stats.healthRegen` to normal and combat rates. Use `pet.stats` for `crit`, `spellCrit`, `hit`, `spellHit`, `dodge`, `meleeHaste` and `spellDamage`. These values are fixtures. The runner does not calculate gear bonuses.

On Era, use `itemLevel`, `available` and `canSkillUp` in `tradeskill.recipes` to test filters. For a registrar interaction set `interaction.guildCharterCost` in copper and provide a free bag slot. Close the registrar explicitly when testing interaction state.

At level 9, player movement uses `walkSpeed`, `runSpeed`, `swimSpeed` or `flightSpeed` unless you set `currentSpeed`. Use `player.sheathState` 1 for sheathed, 2 for melee or 3 for ranged. Ground jump checks can inspect `player.jumping` while the key is held. The runner does not simulate gravity or dispatch world clicks.

For pending spells, set `targetItemID` or, on Forever, `targetQuestIDs = { [17] = true }`. Set `criteriaSpell` on the current quest offer to test criteria independently of the selected log entry. Forever offer reads also use `hideRequiredItems`, `suggestedGroup`, `rewardSkill`, `rewardCurrencies`, `choiceCurrencies` and `requiredCurrencies`. Use structured rows for currency detail checks.

For a known repair price, supply `merchant = { canRepair = true, repairAllCost = 33 }` in copper. A successful repair or replacement equipment clears the quote. An estimated price lowers confidence.

For Forever merchants, set `merchant.currencies` to a list of currency IDs. An item with `filters = { [LE_LOOT_FILTER_BOE] = true }` appears under that filter and All. Omit `filters` for a row visible under all filters. Set `refundable = false` for a nonrefundable item.

Set `input.device` in `ctx.character` to `"mouse"`, `"gamepad"` or `"keyboard"` for the current device. An enabled gamepad alone does not select it. For offline movement, call paired functions such as `MoveForwardStart()` and `MoveForwardStop()`. Movement, strafing, move-and-steer and autorun share the moving flag. Left and right turns have separate events. An updated player snapshot replaces held directions. These calls simulate transitions only. They never drive hardware or advance coordinates.

Vehicle next and previous seat calls cycle through empty eligible seats when the current seat permits switching. Root seats supply vehicle controls. `SaveRaidProfileCopy(name)` remembers one profile's options and position for dirty checks and restoration. Deleting that profile clears the copy.

In `ctx.character`, set `player.fullControl=false` to disable trade in the unit menu. The flags `player.outOfBounds`, `player.newlyBoosted` and `player.threatWarnings` default to false. Use `player.playTime="partial"` or `"none"` with `player.billingRestMinutes` for the playtime warning. Omit the restriction for normal play. These values are snapshots. Attack start and stop update slots marked `attack=true`. Supply a live attackable target or another unit token. Name matching checks only the selected target.

Era raw quest pin indices follow the selected map’s `GetQuestPOIs` list before visibility filtering. Forever quest sound clearing affects future plays only. Treat both conventions as chosen evidence.

For an Era team season fixture, check `ctx.character().arenaCharterRequests` only for outbound purchase and submission arguments at an open registrar. No payment or team creation follows.

Era accepts explicit `pvp.previousArenaSeasonUsesTeams` and `pvp.arenaTeamRosterShowOffline` booleans as chosen behavior. The roster preference requires `arenaSeasonUsesTeams=true` and an `arenaTeams` catalog. Pass the preference explicitly to the member count query.

Set `lfg.traceJoinRequests=true` on Era to check `ctx.character().lfgJoinRequests` against the pending selection or an explicit single dungeon. The trace records chosen request intent. Finder availability and queue membership stay unchanged.

With `ctx.character({macros=...})`, check `EditMacro` by reading the same slot after `UPDATE_MACROS`. The harness keeps fixture indices stable across renames. The Era stock editor probe checks readback by name and slot. It cannot verify native reordering or saving to disk.

Era supports `lfg.legacySearch.browse.traceRequests=true` with an explicit `typeID` and `dungeonID`. Read `ctx.character().legacySearchRequests` to check arguments and order. Treat this as chosen intent only. The fixture cannot verify server acceptance or enable a finder.

To assert outbound calls only, set `pet.traceSpellbookActions=true` on either client or `trade.traceCurrency=true` in an open Forever trade. Read `ctx.character().petSpellbookRequests` for slot and target or `ctx.character().tradeCurrencyRequests` for type and amount. Both traces mark calls as chosen. Check actual action placement and trade results separately.

For a shared scale on both clients, give `player.gmSurveyQuestions` one or more questions without individual answers and set `player.gmSurveyAnswers` to a dense list of nonempty labels. `GMSurveyNumAnswers()` reports its length as a chosen value. Answer indices start at one and submitted ranks start at zero.

For either client, `quests.tracePOIOverlap=true` records single nonnegative integer requests to both quest pin overlap setters in `ctx.character().poiOverlapRequests` as ordered `{api,index}` records. Use this to assert setup calls only. Client acceptance and pin geometry remain unverified.

In `ctx.character().unlearnSpecializationRequest`, expect an index on Era and a record with `specIndex` and `isPet` on Forever for an explicit player or pet specialization. Character reset and reload clear transient specialization, silence, atlas and table inspection requests.

On both clients, use `ctx.character().silenceRequests` to inspect requests for a configured channel roster member or party member. These traces establish call order and arguments only.

Use `channels.invites={{channel="Workshop",inviter="One"}}` for pending invitations. Joining or declining removes that channel's invite. On `pvp.scores` rows set `faction=0` for Horde or `1` for Alliance. The faction tab filters indexed score and stat queries until the next PvP snapshot. Select all with `nil` on Era or `-1` on Forever.

On both clients, use `lfg.queue={id=11,category=1,mode="suspended",suspendedPlayers={"One"}}` for a paused queue. Optional fields include `comment`, `achievements` and `noPartialClear`. Mark the local proposal member with `isPlayer=true`. Use `lfg.readyCheck={isRequeue=true,battlegroundName="Basin"}` for a battlefield ready check. Omit the name for a dungeon. For an LFG group, `lfg.partyID` identifies its dungeon outside the instance. Set the dungeon's `category`, `lfg.canTeleport` and `lfg.serverControlledBackfill` as needed. A teleport request leaves arrival to the next `ctx.character` snapshot.

Use only the boolean `account.kioskSession.loginAvailable` for synthetic kiosk login branches. The returned fields are chosen placeholders. Treat configured kiosk start requests on either client and Forever housing reset and god mode requests as chosen. Verify request intent only. On Forever, read `account.kioskSession.godModeRequested` before replacing the account fixture.

Forever supports `ctx.state({tutorialCombat=...})` for an explicitly restricted tutorial player. Treat slots 2, 8 and 12 of `C_Tutorial.GetCombatEventInfo()` as chosen during `TUTORIAL_COMBAT_EVENT`. Other fields and native timing need live evidence.

For arrow callouts on either client, supply `ctx.state({arrowCallouts={[42]=true}})`. Assert only the acknowledgement request IDs in `ctx.state().arrowCallouts.requests`. Check display and dismissal separately.

Forever accepts `ctx.state({prototypeDialog={options={[31]={[2]=true}}}})` to trace dialog requests by instance and option in `ctx.state().prototypeDialog.requests`. An enabled, authorized `ctx.character` Discord fixture records refresh attempts in `discord.authRefreshRequested`. Neither trace establishes a service response.

With pinned UI source on either client, inspect `ctx.character().scriptRequest` and `ctx.character().tableInspectRequest` after the stock debug command guards pass. Script text stays inert. Table inspection accepts plain data paths only. Plans retain their existing command allow list.

On Forever, `SortBGList()` uses optional `pvp.battlegrounds` row fields named `sortRank` in ascending order and preserves the selected battlemaster. Without ranks the order is unverified.

Set `pvp.battlemasterIndex` to a one-based `pvp.battlegrounds` row with `groupsAllowed=true` and, on Era, `instances={21,32}`. Accepting a confirmed battlefield slot before its `portSeconds` countdown ends changes its status to active. Declining removes the slot. Set `canBeRaidTarget=false` on a unit to exclude it from raid targets. A pending trade enchant permits item targeting.

On both clients, set `lfg.locks={{lfgID=11,reason=7}}` for the player or put the same list in `lfgLocks` on a `group.members` row. Optional fields are `subReason1`, `subReason2`, `secondReasonID` and `secondReasonString`. The player is first in lock queries. A blocked party member can prevent the group from joining while the player remains eligible.

To block a tank in one of two slots, use `ctx.character({lfg={dungeons={[11]={roleLocks={[1]={{reason_id=7,reason_string="Level"}}}},[12]={}},roleCheck={slots={11,12}}}})`. Roles 1, 2 and 3 mean tank, healer and damage. Each reason needs a numeric `reason_id` and can include `sub_reason` and `reason_string`. The simulation warns when some slots block a role and disables it when all selected slots block it. An empty selection leaves roles available. Omit `roleCheck` from the next LFG snapshot to end the check.

On Forever, use `ctx.character({lfg={dungeons={[11]={name="Cave",category=1}},choiceOrder={-7,11}}})` for a dungeon choice under header -7. Set `groupID=-7` on its dungeon record to test collapsing that header. Set `playerEligible=false` or `groupEligible=false` to exercise a blocked queue. The existing `queue={category=1,id=11}` fixture still works. Use `SetLFGDungeon` then `JoinLFG` to queue selected entries. Clearing choices leaves active queues intact.

For a random slot, supply `pool={11,22}` on the dungeon row and include both IDs in `dungeons`. Set `randomCategory` on that row and `bestChoice` on `lfg`. Use `encounters={{name="Boss",killed=true}}` for progress and `link` on reward and shortage items. Use `queueRoles={leader=true,tank=true}` for selected roles. Set `roleCheck={category=1,id=11,slots={11},members={{}},isRequeue=false}` on `lfg` to start a role check and omit it from the next snapshot to end the check.

Level 9 `ctx.state` accepts `voice` with `voices`, `voiceOptions`, `channelKeys`, `overrides[language]` and `combat.enabled`. Use `characterServices.distributions`, `boosts` and `transfers` for local service checks.

Use `azerite.empoweredItems[itemID].tiers`, `powers`, `essences`, `milestones` and `slotted` with character item `selectedPowers`. On Forever, `progression.artifactUI.location` selects a character item with `artifact.powers`, `appearanceSets` and `relicSlots`. Supply rank costs in `progression.artifactCosts[tier]`.

Level 9 `ctx.state` accepts `catalogShop` with `enabled`, `categories[].sections[].productIDs`, `products[id]`, `balances` and `refunds`. Purchases stay local and pending.

On Forever, supply `delves.entrance.tiers`, `companions[id]`, `previews[item][context]` and `eligible[unit]` for delve queries. Set `progression.soulbindForge` and `soulbinds[id].tree.nodes` within progression for conduit editing. Supply `challenge.weekly` with `interaction`, `available`, `generated`, `activities[].claimID`, `progress` and `combined` for the chest. Progress arrays follow display order. Mythic+ upgrades use `challenge.rewards[level].weekly`.

Level 9 `ctx.state` accepts `housing` with `enabled`, `inside`, `onPlot`, `owned`, `neighborhoods` and `initiative`. Set `inside` for a house or plot and `onPlot` for the exterior. Supply `layout.rooms[guid]`, `exterior`, `blueprints`, `catalog.entries` and `decor[guid]` for editor checks. Catalog searches complete synchronously. Fixture results cannot establish live permissions or placement validity. Compare consecutive enabled snapshots to test market, editor and catalog refreshes. Storage changes identify the affected record, entry type and variant. Only Forever exposes blueprint requests.

Use `challenge.season`, `displaySeason`, `rewardSeason`, `seasonScores`, `history` and `maps` for challenge queries. Mark completed history rows with their season and `thisWeek` or `lastWeek`.

Level 9 `ctx.state` accepts a `commentator` snapshot with `maps[].instances[].teams[].players`, `camera`, `history` and `settings`. Supply `unitToken` and player or pet data for slot lookups. Use `ctx.character` with `pvp.match` for dampening.

Level 9 on both clients uses the explicit `pvp.spectator` flag for spectator requests. Supply `pvp.spectateTarget` for name and slot quality reads. Inspect `pvp.spectateRequest` for intent and supply server outcomes separately. Requests and target reads limit confidence to PARTIAL. On Era, the legacy `WantsAlteredForm()` query uses an explicit `player.wantsAlteredForm` boolean as chosen evidence.

Forever level 9 accepts `garrison.monument` in `ctx.state` for trophy catalog, preview and selection checks. Supply explicit `listResult`, `selectionResult` and `saveResult` booleans for callbacks. This does not load the excluded garrison panel.

Forever `ctx.state` accepts `garrison` with `sites`, `followers`, `followerTypes`, `abilities`, `recruiter`, `missions`, `shipments` and `trees`. Use recruited `followerID` values in a mission's `followers` array. Supply `durationSeconds`, `success`, `bonusRollSuccess` or `autoCombatResult` for deterministic outcomes.

Level 9 `ctx.state` accepts numeric or named `gameRules` keys. Use `currentRecordID` and `modes` rows with `recordID`, `mode`, `classes` and `display`. Set `ctx.character` input under `input.gamepad`. Supply `devices[id].raw`, zero-based `buttonNames` and `axisNames`, and `configs` keyed by vendor and product in each row's `configID`. Call `ApplyConfigs` to apply raw mappings.

For Forever action edits, set `input.gamepad={firstStorageSlot=200,firstPetStorageSlot=300,firstActiveStanceSlot=400}` in `ctx.character`. These example starting indices are fixture values. Each configured range starts at a positive integer. Standard pages hold 84 actions in total. Pet and active stance ranges each hold eight. Omit the stance offset when no stance is active. Unconfigured ranges accept no slots.

Use `ctx.character` with `traits.configs[id].nodes`, `currencies` and `stagedNodes` for talent edits. Use `social.bnet` and `channels` for accounts and rosters. Use `ctx.state` with `chat.lines` for messages and `uiWidgets` for widget sets, layouts and per-row `unitVisualizations`.

Level 9 currency fixtures use `ctx.character` with `currencies.list` rows keyed by `id`. Supply `count`, `max`, `maxWeeklyQuantity`, `quantityEarnedThisWeek` and `containers[minimumQuantity]`. For Forever transfers, set `isAccountTransferable` and `transferPercentage` on the row. Add `currencies.account` rows with `characterGUID`, `currencyID` and `quantity`. Set `currencies.pending` to keep the account data request pending.

For [gameplay callbacks](addon-tests.md#gameplay-callbacks), compare explicit toy ownership and dig-site snapshots. Use `lootNotifications` for incoming loot displays. An item with both `bound` and `tradeable` set needs a matching `SellCursorItem()` confirmation at the merchant. Supply vehicle pitch only while in a vehicle. Update duel range only after acceptance.

Set `ctx.character` ownership in `player.toys[itemID]` and toy metadata in `ctx.state` under `toyBox[itemID]`. Keep `account.heirlooms[itemID]` boolean. Put optional metadata in `account.heirloomCatalog[itemID]` and eligible upgrade targets in `account.pendingHeirloomUpgrade`.

Use `ctx.character` quest rows with `timeLeft`, `totalTime` and `worldWatchType`. Set `quests.maxNumQuests`, `quests.bountySets[mapID]` and `quests.zoneStories[mapID]` as needed. Use `spellbook.tabs` with `skillLineID`, `isClass` and `offSpecID`. Spell records accept `levelLearned`, `flyout`, `autoCastAllowed`, `autoCastEnabled` and `visibility`. Spell cooldowns remain in `cooldowns.spells[spellID]`.

Level 9 accepts an optional `player.profiler.message` in `ctx.character`. Supply `type` from `Enum.AddOnPerformanceMessageType`, `metric` from `Enum.AddOnProfilerMetric`, nonnegative `metricValue` and `thresholdValue`, and `addOnName` for a specific addon. With matching Blizzard UI source, advance ten virtual seconds to poll the warning. This fixture simulates an engine decision. It cannot establish live performance thresholds.

Level 9 player and group fixtures use `ctx.character`. Set `player` appearance and unlock fields, `social.friends`, `social.ignores` and `social.whoDirectory` for repeatable searches. Set `group.lootMethod`, `group.confirmations`, `group.abandonVote` and member `abandonResponse` for party changes. Use `guild.members`, `guild.rankFlags`, `guild.news` and `guild.rewards` for roster and permission checks. Set `pvp.battlegrounds`, `pvp.arena` and `pvp.rewards` for battlefield queries. Use `ctx.state` for `zonePvP`, `mounts` and `stable`. Server outcomes and timing require separate evidence.

On both clients, changes to `ctx.state` modelInfo scenes, actors, displays or cameras emit one `UI_MODEL_SCENE_INFO_UPDATED` after installation. With clubs enabled in both `ctx.character` social snapshots, replace `streamsPending = true` on a club with an explicit streams list for the same clubId to emit `CLUB_STREAMS_LOADED(clubId)`.

Era accepts `incomingAccountCurrency = true` and `incomingAuctionReplication = true` through `ctx.state` for listener tests only. Use the currency and auction requests on Forever. Keep supplied notifications separate from evidence of service behavior.

For Forever, `ctx.character({ eclipseDirectionNotice = "moon" })` supplies one inbound event. Keep automatic Eclipse state changes and `GetEclipseDirection` checks on Era.

Use `trainer.services[].requiredLevel` and `skillRequirement = { name, rank, met }` for visible trainer rows. On Forever, supply `auctions.rows[].itemKeyInfo` and optional `filteredItemKeyInfo` for the exact item key. Bundled mock labels alone give no coverage credit.

Level 9 commerce fixtures use `ctx.character({ tradeskill = { recipes = ... } })` and `ctx.state` areas `auctions`, `orders` and `tooltipData`. In Forever, pass a `C_FunctionContainers.CreateCallback` handle to order queries. Advance the simulation to receive a page. See [fixture contracts](contracts.md#character-and-c_-state-models).

Level 9 `ctx.state` accepts `barber` for character customization and `transmog` for the wardrobe. Use inventory slot numbers for `sets[id].slots` and custom sets. Use `Enum.TransmogOutfitSlot` for outfit edits. See [fixture contracts](contracts.md#character-and-c_-state-models).

For Forever social panel tests, set `social.socialUIEnabled` in `ctx.character`. Set `social.quickJoinSupported` and `social.quickJoinEnabled` before first opening the panel to include Quick Join. These three optional flags default to false.

For community settings tests, use `ctx.state({locale={available={{localeId=11,localeName="enUS"}}}})` with your fixture IDs. The example ID is synthetic. Advance the clock after a successful club posting request to deliver its notification. Use microseconds for club ticket timestamps and seconds for creation durations.

Level 9 social fixtures use `ctx.character` for `social.clubs`, `social.finder`, `social.applications` and `lfg`. Use `ctx.state` for `voice`. Supply new application statuses in the next social snapshot to simulate server invitations. See [fixture contracts](contracts.md#character-and-c_-state-models).

Level 9 `ctx.state` accepts `calendar`, `mounts`, `petJournal`, `petBattle`, `petBattleData`, `petBattleQueue` and `petBattleDuel`. On Forever, supply `petJournal.legacySummonError={errorType=17, message="Unavailable"}` to simulate a legacy critter summon error. A battle action selects a move. Supply the next round with a new `petBattle` snapshot. See [fixture contracts](contracts.md#character-and-c_-state-models).

At level 9, give a Lua-created font string a font template or call `SetFont` or `SetFontObject` before writing nonempty text. A bare font string raises `Font not set` on both clients.

Level 9 widget fixtures can set `ctx.character({ input = { fieldSizes = { Title = 64 } } })` for a named font string's byte limit. Model fixtures under `screen.models.displays[displayID]` can supply `animations`, `geoReady` and `worldScale`. See [contracts](contracts.md) for simulator limits.

## Upgrades

Apply each row whose number is above the addon's stamp. A row never asks to remove or rename what an earlier row added.

| Upgrade | What to add |
| --- | --- |
| doc 1 | The stamp, the `AGENTS.md` section, the integration file, the integration tests, the version step first and the no-Lua-error step last in every plan. |
| doc 2 | Nothing to add. `pcall` around CheckThat calls and a CI clone of CheckThat at a pinned commit are allowed: keep them where the addon has them. |
| doc 3 | The no-Lua-error step uses `contains: "[<Addon>]"`. The integration file undoes test settings when CheckThat is missing, with its test. `offline.toc` and `offline.tocs` are paths from the repository root. The `AGENTS.md` section has the "before CheckThat work" bullet. `OptionalDeps: CheckThat` and `commands:` are optional (see Rules and Plans): keep them where the addon has them. |
| doc 4 | A `ct test` with `checkThat = { api = n }` one level below the newest function the integration calls. A toolkit whose `ct test` refuses `{ api = n }` predates it: skip that test and report it. |
| doc 5 | Run `ct lines --strict` again: a format-string line whose value the same file quotes is now found, so drop it from the report. Rewrite a `contains` on the end of a log line as a `pattern` from the line's start. Stop ignoring the exit code of `ct lines --strict` where that only hid such misses. A toolkit that still misses them predates doc 5: keep the report. |
| doc 6 | When the addon has test settings: meet the rule "Test settings never outlive a run" and add the test-settings tests from [Tests](#tests). Test settings that a run turned on but a hand toggle also controls follow the run marker. An addon without test settings has nothing to add. |
| doc 7 | Raise each offline block to level 9 and re-run `ct offline` and `ct test` (see `offline 1-9`). Check every `(typed default)` entry in the answered-nothing list; mock or record any call a step depends on. Keep level 8 if the toolkit's newest level is 8. |
| doc 8 | Re-run `ct validate` and `ct replay-flow` on plans with `purpose`: fix multi-sentence `action.text`/`expect` strings, manual steps whose assertions settle alone, and missing `Press Pass.` prompts. Use `Plan.REV 5` probes or `background: true` where they replace manual checks. |
| doc 9 | Review [verification](#verify) for both clients. Check the target version, replay hooks, focused handoff and fresh evidence across reload. Check local UI source, default answers, mock dependence, blocked actions, table integrity, assertion labels and event delivery before relying on offline results. See [addon tests](addon-tests.md) for optional fixtures. |
| api 1 | `Report` for typed results; a `facts` log source in plans that check them. |
| api 2 | A `version` entry and any entry a plan `call:` needs. |
| api 3 | `OnRun` and `ActiveRun` when the addon has test settings a plan needs; a login cleanup with `ActiveRun`. |
| api 4 | `Commands` with the addon's slash prefixes. |
| api 5 | `Snapshot` for bounded in-memory structured assertions, and `step.suite` for combat-aware entry batches. |
| plan 1 | A plan per addon under `plans/`, compiled to `build/`. |
| plan 2 | `commands:` in a plan when the author accepts CheckThat 1.0.0 as the minimum. |
| plan 3 | Use `within` for timing in a sequence on an `entries` log, and the `money`, `bag-free-slots`, `item-count` and `frame-text` state probes in place of player steps that read those values. |
| plan 4 | Use the `bind-location` and `in-combat` probes, `call:` on a step the player judges when an entry proves part of it, and `capture` to carry a value from one step to a later one. |
| plan 5 | Use 1-item `Do`/`Expect` checklists, `background: true` steps, `suite`, `snapshot` assertions, and the read-only `frame-rect`, `frame-overlap`, `frame-alpha`, `frame-strata`, `frame-texture`, `frame-enabled`, `cvar-value`, `tooltip-line`, and `is-secure` probes. |
| offline 1-9 | Declare the current level on new offline blocks. Raise existing blocks and run them: fix the block or fix real addon defects; if neither applies, keep the old level and report it. For level 8, place TOC `## Dependencies` and `## OptionalDeps` addons beside the addon folder under `--addons` (missing required dependencies fail the load), drop mocks replaced by level 8 defaults, and keep `{ level = 7 }` on any `ct test` that requires level 7 answers. For level 9, documented unmodeled functions return typed defaults (`0`, `false`, `""`, or `nil`) and appear as `(typed default)` in the answered-nothing list; mock or record any call a test relies on. |
| ctx 8 | Check level 9 provider installation with `ctx.uiSourceInstalled(name)`. Inspect `ctx.namedTextColors(fontString)[name]` for named RGB triples on either client. On Forever, inspect `ctx.itemTextColors(fontString)[quality]` before and after a color refresh for the RGB triple of a named item quality tag. After setting a non-channel cast in `casting`, use `ctx.character({ castResult = { unit = "player", outcome = "succeeded" } })`. See [spellcast outcomes](addon-tests.md#spellcast-outcomes). |
| ctx 7 | `ct.test` options `delayedServer = true` (with `ctx.settle()`) and `scenario = "id"`, plus `ct test --confidence-min` gating and `guessedKeys` reporting. Nothing to change unless opting into async server simulation or scenario tracking. |
| ctx 6 | Behavioral UI interaction primitives (`ctx.click`, `ctx.hover`, `ctx.leave`, `ctx.type`, `ctx.key`, `ctx.drag`, `ctx.scroll`, `ctx.tooltipLines`, `ctx.assertClean`) and `ct test --confidence`. Use them to test interactive addon behavior, not just load. |
| ctx 5 | `ct.test` option `predicts = { "step.id" }` links unit tests to `ct drift --tests` and `ct capture-drift`; `ct mutate <addon>` runs mutation testing on an addon's `ct test` suite. Nothing to change unless a test predicts plan steps. |
| ctx 4 | `ct.test` option `failOnError` (level 9: `true` fails when an error reaches the default error handler; `false` opts out under `--strict`). Nothing to change unless a test opts in or out. |
| ctx 3 | `ctx.character({ ... })` and `ct.test`'s `state` option populate the level 9 character state (gear, bags, auras, quests, spellbook, talents, action bars, group, target, money, reputation, skills, mail, guild, currencies, cooldowns) and fire matching events. Replace mocks of `GetInventoryItemLink`, `UnitName("target")`, or `GetNumGroupMembers` with it when a test sets the same state. |
| ctx 2 | `ctx.addonSent()` for addon messages, `ct.test` option `level`. Nothing to change unless a test sends addon messages. |
| ctx 1 | `ct test` files that use `ctx` as documented in addon-tests.md. |

## Agent instructions for the addon

Put this section in the addon repository's `AGENTS.md` (or `CLAUDE.md` when the repository has only that). If a `## CheckThat` section exists, put the stamp line and the two bullets about the contract first in it, keep the rest, and change only lines this contract contradicts. Replace the placeholders, and keep the stamp line exact so the next run of this procedure can read it.

```markdown
## CheckThat

CheckThat integration: doc <doc>, api <api>, plan <plan_revision>, offline <offline_level>, ctx <ctx_api>

- To update the integration, follow https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/agent-integration.md.
- Before any change to the CheckThat integration file, a plan or a ct test, fetch that file and compare its ct-integration block with the stamp above. If any number there is higher, follow its Procedure first.
- All CheckThat calls live in <integration file> and are guarded; the addon works without CheckThat.
- plans/<name>.yaml is the plan of record. Update it in the same change as any log line, fact or entry it checks. Never rename a step id.
- Before handing a plan to a tester, run the Verify commands of that file on each plan.
```
