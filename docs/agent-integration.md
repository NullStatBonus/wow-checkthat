# CheckThat — Integration contract for coding agents

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

For an existing addon, ask your coding agent to apply the CheckThat integration contract. Give it this file and the matching toolkit version. For human setup, see [Make your addon testable](debug-logging.md) and [Add CheckThat to an existing addon](adopting.md).

To find the current contract, start at [agent-integration.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/agent-integration.md). For a released integration, open the contract from the matching release tag, such as `https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/<tag>/docs/agent-integration.md`. For a pull request review, use this file and the toolkit built from that PR's commit. Read the contract fresh for each update. Relative documentation links refer to files at the same tag or commit, including when you fetch the raw Markdown.

## Current contract

```ct-integration
doc: 12
checkthat: 1.9.0
api: 5
plan_revision: 6
offline_level: 11
ctx_api: 11
```

| Key | Meaning | Where the addon meets it |
| --- | --- | --- |
| `doc` | Revision of the integration rules. All rule changes in one PR or release share one revision. | The stamp (below). |
| `checkthat` | CheckThat addon and toolkit version for this contract. | Tools the author installs. |
| `api` | `CheckThat.API_VERSION` in game and in `ct test`. | The bridge file. |
| `plan_revision` | Newest plan format revision. `ct compile` writes `needs:` for it. | `plans/*.yaml`. |
| `offline_level` | Newest `offline.level` of a plan's offline block. | `offline:` blocks. |
| `ctx_api` | `ct.API` in `ct test` files: the `ctx` hook API. | `ct test` files. |

CheckThat 1.9.0 raises `doc` to `12` and defaults `ct test` to offline level 11 (requiring `ct setup --ui-source` for Blizzard's UI code, or `level = 9` / `CT_TEST_LEVEL=9` without it), with delayed server replies and Forever dungeon secret values (see `doc 12` in [Upgrades](#upgrades)). The bridge API (`api: 5`) and plan format (`plan_revision: 6`) stay backward compatible. For an in-game handoff, describe the [three category controls](features.md#categories-and-the-tracker) by action. Save or cancel an open note before changing steps or runs, importing, reloading or recording a verdict with a slash command.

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
| plan major 2, revision 6 (rendered requirements) and ctx 9 (optional checkpoint bindings) | 1.6.0 |
| ctx 10 (`savedVariablesFile`, `ctx.quit`, `ctx.crash`, `ctx.savedText`) | 1.8.0 (toolkit) |
| plan key `resultPause` (older versions ignore it and pause for 3 seconds) | 1.9.0 |
| offline level 10 (Blizzard's own UI code on every load), `ct setup --ui-source` and `CT_TEST_LEVEL` | 1.9.0 |
| offline level 11 (level 10 with a server that replies later, and secret unit identities in a Forever dungeon) | 1.9.0 |
| ctx 11 (`ct.test` options `server`, `secrets` and `clientState`, `ctx.server`, `ctx.secretAnswers`) | 1.9.0 |

## Procedure

Do these steps in order. Stop and ask the author where a step says so.

0. **Check the tools.** Run `ct doctor --tools`. Its first line names the toolkit, such as `tools: CheckThat 1.9.0`. If that version is older than `checkthat:` above, stop and ask the author to update to the matching toolkit ([setup.md](setup.md)). Do not apply a row the installed tools reject. Never run plain `ct doctor`: it reads the author's game folders and prints account and character names.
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

- Write offline unit tests with `ct-write-tests`, write and revise plans with `ct-test-plan`, and read finished runs with `ct-verify` when the skills are installed ([skills.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/skills.md)). Without the skills, follow [authoring-plans.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/authoring-plans.md) and validate with the format in [test-plan.schema.json](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/schema/test-plan.schema.json).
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

Add an `offline:` block to a plan only when the plan's steps need the fake client to replay addon code (`ct offline`). New blocks declare the `offline_level` above (doc 12). `offline.toc` and `offline.tocs.era` and `.forever` are paths from the repository root, such as `<AddonFolder>/<Addon>_Vanilla.toc`, so the block runs on any clone and in CI. For `ct verify-addon`, each client path must point to the same TOC that `ct test` selects for the target. Reference: [offline-and-recordings.md](https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/offline-and-recordings.md).

## Verify

For new or revised plans, require [offline handoff verification](verification.md#check-a-plan-before-handoff). Start with instrumented foundation workflows. Keep elaborate feature journeys optional. Review the route, map cards to tests in `NAME.review.json`, and run `ct check-plan` on each set in import order. For `ct: 2`, [set up Playwright](visual-setup.md) and include `--visual`. Report remaining player observations separately. Withhold ready status on failure.

Use [Verify an addon](verification.md) for the per-client workflow and the live evidence handoff.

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
# ct: 1
ct check-plan <AddonFolder> plans/<name>.yaml --out build/review.json
# ct: 2
ct check-plan <AddonFolder> plans/<name>.yaml --visual --art <private-art-directory> --out build/review.json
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

### Optional level 9 fixtures

For a control attached to Blizzard UI, look up the host in the local [window inventory](stock-windows.html) for each client. Use the [stock window example](addon-tests.md#test-against-a-blizzard-window) to check the real load path. Report a supplied host separately.

See [Level 9 fixture notes](fixture-notes.md) for detailed examples. Find fixture fields and callback examples in the [ctx reference](addon-tests.md#the-ctx-reference), [conditional compatibility fixtures](addon-tests.md#conditional-compatibility-fixtures), and [gameplay callbacks](addon-tests.md#gameplay-callbacks). Check the [fake client behavior notes](addon-tests.md#behavior-notes) before relying on fixture output. For client coverage and confidence, use [Verify an addon](verification.md) and the [support rubric](support-rubric.md).

Use the [UI source check](offline-and-recordings.md#run-blizzards-own-ui-lua-optional) to prepare each client and require named providers with `--ui-helper NAME`. Check `uiSourcePin`, `uiSourceProviders` and `uiSourceErrors` for each configured load. Zero providers limit confidence to PARTIAL. An absent count leaves source coverage unknown. A throwing panel function can leave an assertion passing at PARTIAL confidence. The strict gate rejects these failures.

For a Forever test of Blizzard event routes at level 9, call `GameEvent.InitEvents()` inside the fixture before firing the event. The harness leaves these subscriptions off at startup. Check a handler effect separately from event delivery. A stub or typed default called directly inside the handler appears in the offline report without its event arguments. For a scrolling list, advance the clock through interpolation before checking its final offset.

At level 9, `ct verify-addon` checks for blocked actions, retained frozen table changes and disallowed secret keys before each reload and at test completion. These violations and secure callback errors fail verification for both named tests and plan offline blocks, even with `failOnError=false`. Ordinary tests keep their assertion result and report a named warning with LOW confidence on that client. Call `ctx.assertClean()` while the affected tables are still reachable.

Level 9 rejects `rawset` with a secret key on tables marked `DisallowSecretKeys`. It also checks for retained secret keys on tables marked `DisallowSecretKeys` at `ctx.assertClean()`, including with `allowTaint=true`. Keep Era’s `SetTableSecurityOption` and Forever’s `settablesecurity` defaulted. Native access restrictions need live evidence.

Level 9 tracks frozen table identity and blocks explicit raw writes, metatable replacement, insert, remove and sort on frozen tables. `ctx.assertClean()` compares shallow contents and metatable identity even with `allowTaint=true`. Weak snapshots allow collection. Level 9 rejects new keys immediately on frozen plain tables. Collected entries and restored changes to existing keys can escape detection. Level 9 rejects freezing known shared client tables. Keep `table.freeze` unresolved for existing keys, tables with their own metatables and general cross-addon ownership.

At level 9, `ctx.assertClean()` reports insecure calls to `SetMoveEnabled`, `SetTurnEnabled`, `Stuck` and `PortGraveyard` even outside combat. Allowing taint does not suppress blocked actions. Secure execution effects remain unresolved.

Level 9 consumes each true `ctx.state` limitedInput allowance once per supplied map. Explicit false or spent allowances block addon attempts for `ctx.assertClean()`. A click consumes MouseDown and MouseUp together. Missing allowances, unsupported arguments and simulated secure calls stay unresolved. No mouse input is sent.

A true return from `SecureActionButton_OnClick` means the handler accepted the input phase. Native actions and secure snippet strings require in-game evidence. Keep protected actions on real player input.

At level 9, `ctx.click` checks `RegisterForMouse` separately for down and up. `RegisterForClicks` controls click handlers. A button listed in `SetPassThroughButtons` skips the target entirely. Explicitly test any underlying frame separately.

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
| doc 7 | Raise each offline block to level 9 and re-run `ct offline` and `ct test` (see `offline 1-11`). Check every `(typed default)` entry in the answered-nothing list; mock or record any call a step depends on. Keep level 8 if the toolkit's newest level is 8. |
| doc 8 | Re-run `ct validate` and `ct replay-flow` on plans with `purpose`: fix multi-sentence `action.text`/`expect` strings, manual steps whose assertions settle alone, and missing `Press Pass.` prompts. Use `Plan.REV 5` probes or `background: true` where they replace manual checks. |
| doc 9 | Review [verification](#verify) for both clients. Check the target version, replay hooks, focused handoff and fresh evidence across reload. Check local UI source, default answers, mock dependence, blocked actions, table integrity, assertion labels and event delivery before relying on offline results. See [addon tests](addon-tests.md) for optional fixtures. |
| doc 10 | Require [plan checks](verification.md#check-a-plan-before-handoff) before handoff. Map actual addon evidence, review dependencies and minimize repeat actions. |
| doc 11 | Preserve version 1 imports. For rendered plans, bind version 2 cards to observed addon assertions. Verify the exact import with `ct check-plan --visual`. Report pending native checks separately. |
| doc 12 | `ct test` runs tests that name no level at offline level 11, which needs Blizzard's own UI code. Run `ct setup --ui-source` on each computer and in the CI job before `ct test`. Never upload that code or keep it in a CI cache. Where the job cannot download it, set level 9 in the tests and in the offline blocks. `CT_TEST_LEVEL=9` does the same for `ct test` alone: `ct verify-addon` and `ct check` with a plan ignore it. Fix the tests that fail, or give them `level = 9` and report why. Raise offline blocks to level 11 and run them again. A test that passes with `CT_TEST_LEVEL=10` and fails at level 11 shows an addon that trusts the answer to a request, such as a purchase, before the server gave it. Fix the addon: it must wait for the event. In a Forever dungeon it can also show an addon that compares or tests the hidden identity of a unit: check `issecretvalue` first. Frames from level 10 up answer nil for a key that nothing set, so check a failing call against the game's own code before you change the test. |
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
| plan 6 | Choose `ct: 2` for portable visual requirements. Declare rendered checks or an exclusion per card. Keep `ct: 1` for older readers. |
| offline 1-11 | Declare level 11 on new offline blocks. Levels 10 and 11 need Blizzard's UI code (doc 12). Raise existing blocks and run them: fix the block or fix real addon defects; if neither applies, keep the old level and report it. For level 8, place TOC `## Dependencies` and `## OptionalDeps` addons beside the addon folder under `--addons` (missing required dependencies fail the load), drop mocks replaced by level 8 defaults, and keep `{ level = 7 }` on any `ct test` that requires level 7 answers. For level 9, documented unmodeled functions return typed defaults (`0`, `false`, `""`, or `nil`) and appear as `(typed default)` in the answered-nothing list; mock or record any call a test relies on. |
| ctx 11 | `ct.test` option `server`, with `ctx.server.plan`, `ctx.server.orders`, `ctx.server.happen`, `ctx.server.act` and `ctx.server.log`. Test a purchase that comes late, fails, loses its reply or meets another buyer. Run a test in each recorded order of the events that `ctx.server.orders` lists. The answers follow rules, not recordings. With `secrets = true`, `ctx.secretAnswers(frame, "IsVisible")` gives secret answers on Forever: add such a test when your addon reads frames that it did not create. At level 11 a Forever dungeon also hides `UnitGUID` and `UnitName` of units outside the group: test each nameplate, target or mouseover handler there. Option `clientState` sets `ctx.state` areas, such as `gameRules`, before the addon loads. |
| ctx 10 | `ct.test` option `savedVariablesFile`, with `ctx.quit()`, `ctx.crash()` and `ctx.savedText()`. Add a test that opens a file from an older version when your addon upgrades its saved variables. |
| ctx 9 | Use `ctx.capture(label)` to label a visual step or `ctx.capture(cardId, bindings)` to verify its targets. Guard the call with `if ctx.capture then` because ordinary runs and older toolkits omit this helper. Visual checks remain optional. |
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

- To update the integration, start at https://raw.githubusercontent.com/NullStatBonus/wow-checkthat/main/docs/agent-integration.md. Follow the contract from the same release tag or review commit as the toolkit.
- Before any change to the CheckThat integration file, a plan or a ct test, fetch that file and compare its ct-integration block with the stamp above. If any number there is higher, follow its Procedure first.
- All CheckThat calls live in <integration file> and are guarded; the addon works without CheckThat.
- plans/<name>.yaml is the plan of record. Update it in the same change as any log line, fact or entry it checks. Never rename a step id.
- Before handing a plan to a tester, run the Verify commands of that file on each plan.
```
