# CheckThat

CheckThat (`/ct`) is a testing toolkit for World of Warcraft Classic Era and WoW Forever addons: **fast offline Lua unit tests** in a real-surface fake client, and **guided in-game test plans** that verify your addon's logs, facts, and game state automatically.

CheckThat never plays for you. Every in-game action stays a real click or keypress. The runner shows text to copy, a button you click, and reads logs and state.

- **Building an addon?** Start with [Test your addon with CheckThat](docs/getting-started.md) to run fast Lua tests (`ct test`) and build your first in-game plan in under 10 minutes.
- **Running a test plan in WoW?** Jump to [Running a test plan in WoW](#running-a-test-plan-in-wow) below. You do not need Python, LuaJIT, or any build tools.

## Why WoW addon developers use CheckThat

- **Catch Classic Era vs. WoW Forever breaks in seconds.** `ct test` loads your TOC files against each client's measured API surfaces, enums, events, widgets, and templates—spotting `GetItemInfo` vs. `C_Item.GetItemInfo` splits before you open WoW.
- **Catch Lua 5.1 syntax bugs automatically.** Scans every file your TOC loads for LuaJIT extensions that WoW's Lua 5.1 rejects.
- **Test real addon lifecycles without logging in.** Simulate `ADDON_LOADED` / `PLAYER_LOGIN`, `/reload`, character switching (`SavedVariablesPerCharacter`), combat lockdown, `[combat]` state drivers, `C_Timer`, `OnUpdate`, `StaticPopup_Show`, chat filters, slash commands, scanning tooltips, and async item loading.
- **Replay real Blizzard API answers.** Record live return values with CTProbe (`/ctp record`) and replay them as offline mocks instead of guessing return shapes.
- **Get objective evidence from in-game testing.** Replace "looks fine" with guided checklists that check debug logs, reported facts, game state, and Lua errors—then collect runs into Markdown, JSON, or JUnit CI reports.

```lua
-- MyAddon/tests/test_bags.lua — run on both Classic Era and Forever with: ct test MyAddon
local ct = ...

ct.test("counts bag updates and survives /reload", function(ctx)
    ctx.fire("BAG_UPDATE", 0)
    ctx.eq(MyAddonDB.bags, 1, "bag count")
    ctx.reload()
    ctx.eq(MyAddonDB.bags, 1, "bag count after reload")
end)

ct.test("pauses work in combat", function(ctx)
    ctx.combat(true)
    ctx.eq(InCombatLockdown(), true, "in combat")
end)
```

See [Testing cookbook](docs/recipes.md) for copy-pasteable recipes covering Era/Forever splits, async item loads, combat drivers, saved-variable migrations, chat filters, and CTProbe recordings.

## Running a test plan in WoW

1. Copy the `CheckThat` folder into `Interface/AddOns/` (or install CheckThat from CurseForge or Wago) and log in.
2. Type `/ct import` and choose **CheckThat self-test (built-in)** to try it out, or paste a plan string an addon author sent you.
3. Select **Start run**. For each step, read what to do and what to expect, then click **Pass**, **Partial**, **Fail**, or **Skip**. A pass that the logs do not support is recorded as *unverified*.
4. Type `/reload` (or log out) so the game saves your run.
5. Only when sending results to someone else: type `/ct export` and copy the results string.

To collect saved runs and build reports on your computer, see [Collect evidence](docs/harvesting.md).

## Features

### Offline Lua testing & CI

- **Fast Lua tests (`ct test`).** Load your addon's TOC in a fake Era and Forever client with real API surfaces, load order, saved variables, mocks, combat, virtual clock, and nil-read reports. [Details](docs/addon-tests.md)
- **Offline plan checks & recordings (`ct offline`, `ct recordings`).** Script fake-client checks inside a plan YAML, write Lua hooks, and replay real WoW API calls captured with CTProbe. [Details](docs/offline-and-recordings.md)
- **Plan validation & flow checks (`ct validate`, `ct lines`, `ct replay-flow`).** Validate plan YAML, check that asserted log lines exist in Lua source, and dry-run step flow on both clients before opening WoW. [Details](docs/authoring-plans.md)
- **Evidence reports & CI (`ct collect`, `ct report`, `ct diff`, `ct trend`, `ct drift`, `ct coverage`, `ct browse`).** Harvest saved runs into Markdown, JSON, or JUnit XML, spot regressions and flaky steps, measure coverage, and compare offline predictions against live runs. [Details](docs/harvesting.md)
- **Coding-agent skills.** `ct-test-plan` and `ct-verify` (also available as a Claude Code plugin) draft plans and review collected runs. [Details](docs/skills.md)

### In-game test runner

- **Card.** One step at a time: what to do (a checklist with copy boxes), what to expect, and what CheckThat checks. Back, next, and undo. [Details](docs/features.md#step-card)
- **Run button.** Runs the step's allowed commands in order. Hidden during combat. [Details](docs/features.md#run-button)
- **Log evidence.** Reads the addon's debug log and marks each check met or not. Failed or unverified steps keep the first new log lines for the report. [Details](docs/features.md#saved-log-positions)
- **Time between two lines.** Requires a log line within a set number of seconds of an earlier line when timestamps are recorded. [Details](docs/features.md#time-between-two-lines)
- **Automatic steps.** Steps marked `auto` record their own result when checks pass or fail; `async` steps run at run start. Your click still wins. [Details](docs/features.md#automatic-steps)
- **Steps for one character.** Limits a step to a specific class or profession; other characters mark it inapplicable. [Details](docs/features.md#steps-for-one-character)
- **Run start and end.** Addons can register `CheckThat.OnRun` to set up and restore test state when a run starts or stops. [Details](docs/features.md#run-start-and-end)
- **Entry points.** Addons can register functions with `CheckThat.Entry` so a step calls them and checks the result, also on a step you judge yourself. [Details](docs/features.md#entry-points)
- **Values from an earlier step.** A pattern check can keep the value it matched (`capture`), and a later step's check reads it as `{name}`, also after `/reload`. [Details](docs/features.md#values-from-an-earlier-step)
- **Facts from other addons.** Addons can publish named facts with `CheckThat.Report` so a plan checks values directly. [Details](docs/features.md#facts-from-other-addons)
- **Card menu.** The Menu control in the card header imports a plan, ends the run, or clears the plan. [Details](docs/features.md#card-menu)
- **Past runs.** Home lists stored runs so you can reopen, export, or delete one. [Details](docs/features.md#past-runs)
- **Categories and tracker.** Group steps into categories, pick them at start, jump to one, or rerun one. The bar and Categories window (`/ct tracker`) color each category blue, yellow, red, green, or grey. [Details](docs/features.md#categories-and-the-tracker)
- **Unit-test checks.** Check fact values (range, tolerance, type, list, pattern), event counts, and that no Lua error or blocked action appeared. [Details](docs/features.md#unit-test-checks)
- **Game state checks.** Read money, free bag slots, item counts, frame visibility, frame text, where your Hearthstone is bound, or whether you are in combat. Hidden values read as unknown, never zero. [Details](docs/features.md#unit-test-checks)
- **Result sounds.** Distinct sounds for each result, even while the card is hidden. Turn them off with **Play result sounds** in Appearance. [Details](docs/features.md#result-sounds)
- **Reload safe.** Your run and current step survive `/reload`.
- **Screenshots.** A step can ask for Print Screen without CheckThat capturing anything. `ct collect` matches screenshots to attempts. [Details](docs/harvesting.md#screenshots)

## Commands

`/checkthat` is the long form of `/ct` and takes the same arguments.

| Command | What it does |
| --- | --- |
| `/ct` | Open or close the checklist card. |
| `/ct settings [page]` | Open settings: home, plans, appearance, advanced, about, profiles. |
| `/ct help [topic]` | Help for appearance, diagnostics, and runs. |
| `/ct status [topic]` | Show the run status, the settings, or both. Topics: `run`, `settings`. |
| `/ct get <key>`, `/ct set <key> <value>` | Read or change a card setting (`card.scale`, `card.background-opacity`, `card.text-opacity`, `card.locked`, `card.sound`). |
| `/ct debug on`, `/ct debug off` | Record or stop the debug log. |
| `/ct log`, `/ct log clear` | Open the debug report in a copyable window. Clear the log after confirmation. |
| `/ct import` | Paste a plan string, or choose the built-in self-test or a recent plan. |
| `/ct start <addon>` | Start a run for an imported plan. The addon name works in any letter case. |
| `/ct end` | End the current run after confirmation. The card also has **End run** in its Menu. |
| `/ct pass`, `/ct partial [note]`, `/ct fail [note]`, `/ct skip [note]` | Record the result of the current step. Partial means it mostly works. Point at a result button on the card to read what it means. |
| `/ct undo` | Undo the last result. |
| `/ct back`, `/ct next` | Move to the previous or next step. The card also has `<` and `>` buttons. |
| `/ct export` | Show the results string. |
| `/ct macro` | Create a macro for the current step. With **Keep the CT macro on the current step** on, the macro follows each step. |
| `/ct categories` | List each category of the run with its state and its passed, failed, and open counts. |
| `/ct tracker` | Open or close the Categories window. Click a row to add it, jump to its first open step, or rerun it; click `+` to list its steps. |
| `/ct run <category or step id>` | Show the first open step of a category (adding it if not picked), or show one step. |
| `/ct rerun <category or failed>` | Reopen the steps of a category, or every failed or unverified step with `failed`. Earlier attempts stay in the export. |
| `/ct version` | Show the CheckThat version. During a run it also reports the `version` fact so a plan can check for a minimum version. |
| `/ct reload` | Reload the interface so saved variables are written. |

Developer commands. The self-test and the tools use them. They work, but they are not stable: a later version may change or move them.

| Command | What it does |
| --- | --- |
| `/ct macrorun <step id>` | First line of the CT macro (see `/ct macro`). Compares the id with the step on the card and logs `macro run` or `macro stale`. Records no result. |
| `/ct selftest facts`, `/ct selftest error` | Report typed test facts, or raise a test error, for the self-test plan. |
| `/ct fact` | Report a test fact during a run. Used by the self-test. |
| `/ct sound <name>` | Play one result sound: `tick`, `chime-up`, `chime-down`, `attention`, or `finish`. Plays even with Play result sounds off. |
| `/ct census` | Record what this game client provides (globals and their values, the game's text, API tables, enums, named frames, widget methods and scripts, templates) in saved variables for `ct census`. Refuses in combat and waits while you fight. |

## Settings

Open settings with `/ct settings`, or Esc, Options, AddOns, CheckThat.

| Page | What it holds |
| --- | --- |
| Home | Current run (categories with their state, open the checklist, export results), Start a run (import a plan, pick a plan, pick categories, Start run), and Past runs. |
| Plans | Remove a plan. |
| Appearance | Size and opacity, position, Lock position, Reset position, and **Play result sounds** (on by default). |
| Advanced | **Runs to keep**, **Keep the CT macro on the current step** (off by default; see [Macro that follows the step](docs/features.md#macro-that-follows-the-step)), **Run addon self-checks after login** (off by default; see [Entry points](docs/features.md#entry-points)), and Debug (record debug information, show the debug report). |
| About | The command list and help. |
| Profiles | The profile in use, and **Manage profiles**: choose, create, copy, reset, or delete a profile. Characters can share a profile or each use their own. Plans, runs, and the debug log stay the same across profiles. |

Chat names the profile at each login (`Profile in use: <name>.`) and at each switch (`Profile changed. Profile in use: <name>.`). The debug switch keeps its value across a switch, copy, or reset. `/ct status` names the profile in use, and the debug report prints `profile = <name>`.

**Runs to keep** is 5 to 100 (default 20) for all profiles. The oldest runs go first, while any character's current run always stays. Extra runs are deleted when you start a run, exported or not, and chat prints: `Deleted the oldest run (<plan>) to keep 20.` The debug report prints every setting and `Stored: <n> runs (limit <n>), <n> plan copies`.

## Good to know

- Results are saved when the game reloads or logs out.
- A plan with more than 8 categories shows one overall bar on the card. Its start screen has a **Choose categories** button that opens a paged list, and Home pages its list 24 at a time. Use `/ct tracker` to see each category.
- Pass, Partial, Fail, and Skip have optional key bindings under Key Bindings, AddOns, CheckThat. No key is set by default. Keys work only while the card shows a step.
- Blue on the tracker means untested (also while some steps have results). Yellow means partial or unverified. Red means fail, green means pass, and grey means all skipped. [Details](docs/features.md#categories-and-the-tracker)
- CheckThat records Lua errors only while a run is open. With BugGrabber loaded, CheckThat reads BugGrabber's error counts instead of setting its own handler. Each error line names the addon from its file path (`[MyAddon]`), and the first error of a step keeps a short call stack for `/ct log`. BugGrabber and BugSack are optional. Blocked and forbidden actions are recorded by CheckThat itself, so "no Lua error" checks give the same result with or without BugGrabber.
- The **Run** button is not available in combat. It returns when combat ends.
- A plan can read saved variables and globals of any addon, and a results string can include what they hold. The start screen lists the variables a plan reads, and the debug report shows them as `Plan reads`. Check a results string before sharing it: it also includes your character and realm name. [Details](docs/features.md#which-lines-decided-a-check)
- With **Keep the CT macro on the current step** on, bind a key to the `CT` macro to play a plan with one macro key and the result keys. The macro holds `/ct macrorun <step id>` and commands, never a result, and updates out of combat only. Editing the macro pauses updates for the rest of that run; deleting the marker line keeps the macro for good. Steps over four lines or 255 characters get `/ct status`. The debug report shows `macroFollow`.
- A step with more than four commands gets no **Run** button, so no command runs unseen. `/script` and `/dump` are not allowed.
- A plan can target any addon. Its slash commands get **Run** buttons only when that addon registered them in game or declared them with `CheckThat.Commands`. The start screen lists them and the debug report shows `Plan commands`. [Details](docs/authoring-plans.md#commands-of-the-addon-under-test)
- A long plan or step title ends with `...` and shows in full when you hover over it.
- Each run saves the tested addon's version when the game can tell it. `ct diff` and `ct trend --by target` show it.
- A step that checks a log with no saved position stays unverified; it never counts the whole log as new.
- Import refuses a plan with an invalid Lua pattern. A log line that takes too long to match leaves its check unverified, and a very long log may show "still checking the log" briefly. [Details](docs/features.md#unit-test-checks)

## Documentation

### For addon authors

- [Test your addon with CheckThat](docs/getting-started.md): 10-minute quick start using the `HelloCT` starter addon.
- [Set up the tools](docs/setup.md): install the toolkit zip, Claude Code plugin, or checkout; Python, LuaJIT, `ct` on `PATH`, and your WoW folder.
- [Which command proves what](docs/tools-guide.md): decision table, plain-language glossary, optional addons, and stable commands.
- [Test your addon's Lua](docs/addon-tests.md): run fast unit tests in the fake client with `ct test`.
- [Testing cookbook](docs/recipes.md): copy-pasteable `ct test` recipes for Era/Forever splits, async item loading, combat drivers, saved-variable migrations, chat filters, and CTProbe recordings.
- [Write a plan](docs/authoring-plans.md): plan YAML cheat sheet, steps, checks, probes, categories, coverage, and compiling plans.
- [Offline plan checks and recordings](docs/offline-and-recordings.md): `offline:` blocks, Lua hooks, recording real WoW API calls with CTProbe, and offline levels.
- [Make your addon testable](docs/debug-logging.md): debug log patterns and guarded `CheckThat` calls (`Report`, `Entry`, `Commands`, `OnRun`).
- [Collect evidence](docs/harvesting.md): `collect`, `status`, `report`, `show`, `browse`, `diff`, `trend`, `drift`, and `coverage`.
- [Add CheckThat to an existing addon](docs/adopting.md): repository layout, CI recipes, and optional agent instructions.
- [Integration contract for coding agents](docs/agent-integration.md): point a coding agent at it to build or update an addon's CheckThat integration.
- [Plan skills](docs/skills.md): `ct-test-plan` and `ct-verify` for Claude Code, Codex, and other coding agents.
- [Troubleshooting](docs/troubleshooting.md): common errors, causes, and fixes.
- [Feature reference](docs/features.md): detailed in-game behavior and debug log lines.
- [Results format](docs/results-format.md): saved run JSON contract for custom tools.

### For CheckThat contributors

- [Contributing](CONTRIBUTING.md): local environment, coding rules, and pull request workflow.
- [Maintain CheckThat](docs/maintaining.md): repository plans, client census, bundled recordings, run-results format changes, and built-in log sources.
- [CheckThat's own release checks](docs/test-plan.md): CheckThat's own manual in-game release test plan.
- [Publishing](docs/publishing.md): tagging releases, publishing the plugin and toolkit zip, and updating store listings.
- [Localization](docs/localization.md): rules for player-facing strings.
- [Measured contracts](docs/contracts.md): recorded client API and addon measurements.

## Contribute to CheckThat

This repository holds the CheckThat addon (`CheckThat/`), the command-line tools (`tools/`), the starter example (`examples/HelloCT/`), CheckThat's own plans (`plans/`), and the coding-agent skills (`skills/`).

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt   # Windows: docs/setup.md
make test      # build, luajit tests, python tests
make check     # packaging and version checks
make mutate    # on demand: mutate CheckThat/ and list changes the Lua tests miss (LIMIT=300, FILES='CheckThat/Core/*.lua')
luajit tests/replay_plan.lua build/<plan>.ct   # play a compiled plan in the fake client
ct replay plans/<plan>.yaml --sv <fixture dir> # judge log checks against saved variables, no game
ct offline plans/<plan>.yaml                   # run a plan's offline block, no game; --client era|forever|both
ct replay-flow plans/<plan>.yaml               # play a plan on each client
ct lines plans/<plan>.yaml --addon-src <addon folder>   # check asserted log lines and facts in source
ct report --addon-src <addon folder> --plan plans/<plan>.yaml   # report with version and plan checks
```

Requirements live in `openspec/`. Release steps are in [docs/publishing.md](docs/publishing.md).
