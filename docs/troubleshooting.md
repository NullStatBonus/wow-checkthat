# CheckThat — Troubleshooting

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Quick fixes for the most common CheckThat errors and warnings.

| Symptom | Jump to |
| --- | --- |
| A scenario, UI source or handoff stops verification | [Verification and confidence](#verification-and-confidence) |
| `ct doctor` exits `1` when tools are installed | [`ct doctor` exits 1](#ct-doctor-exits-1-even-though-python-and-luajit-are-ready) |
| Missing `luajit` or `python3-venv` error | [Missing LuaJIT or `python3-venv`](#missing-luajit-or-python3-venv) |
| `ct test` finds no TOC or skips test files | [`ct test` finds no TOC or skips files](#ct-test-finds-no-toc-file-or-skips-test-files) |
| `ct offline` fails on `--addons` or `tocs.<client>` | [`ct offline` TOC and `--addons` errors](#ct-offline-cannot-find-your-toc-or-tocsclient) |
| `Globals read as nil in this run` lists your saved variable | [Nil-read report lists a saved variable](#globals-read-as-nil-in-this-run-lists-your-saved-variable) |
| `Insecure scripts exceeded the execution limit` in WoW | [Insecure scripts exceeded the execution limit](#insecure-scripts-exceeded-the-execution-limit) |
| Step stays `unverified` in WoW or in the report | [Steps stuck `unverified`](#steps-stuck-unverified) |
| CheckThat does not receive the test error, or coverage is not `confirmed` | [Error coverage](#checkthat-did-not-receive-the-test-error) |
| No **Run** button on a step card in WoW | [Missing Run button in WoW](#missing-run-button-on-a-step-card-in-wow) |
| A game value is `nil` in a test; `answered nothing` lines | [A value from the game is nil](#a-value-from-the-game-is-nil-in-a-test) |
| `warning: ... Lua 5.1 reads \M as the letter M` | [Escape warning](#an-addon-file-has-an-escape-warning) |
| `ct test` says that Blizzard's UI code is not set up | [Set up the code](#the-run-stops-because-blizzards-ui-code-is-not-set-up) |
| `Missing libraries` listed as `.pkgmeta` externals | [Missing `.pkgmeta` libraries](#missing-libraries-listed-in-pkgmeta) |
| Tests are slow, wait on slots, or hit the time limit | [Tests are slow, wait on slots, or time out](#tests-are-slow-wait-on-slots-or-time-out) |
| A test passes or fails differently after updating | [Test behaves differently at the newest level](#a-test-passes-or-fails-differently-at-the-newest-level) |
| Addon version, CheckThat version, or plan digest warning | [Version-mismatch and stale-plan warnings](#version-mismatch-and-stale-plan-warnings) |
| Warning that updates replace the `evidence` folder | [Installed-copy evidence folder warning](#installed-copy-evidence-folder-warning) |

## Verification and confidence

| What you see | First check |
| --- | --- |
| Tests pass but a required scenario fails | Look for a filtered test, a client omission or a changed label under `missingChecks`. Compare the assertion in `failedCheck` with the expected state. |
| `PARTIAL` with all assertions passing | Read the scenario's `fidelity` and the [support rubric](support-rubric.md). Check the named default, event field, template or inferred dependency. |
| The UI source check rejects a folder | Check the active environment first. A configured path overrides the cache. Verify the client, commit, build and clean working tree. [Prepare the pinned sources](offline-and-recordings.md#run-blizzards-own-ui-lua-optional). |
| A deliberate defect survives | Run the clean case and compare the operator, exact source line and expected diagnostic with the [fault definition](verification.md#break-the-counter-in-a-copy). |
| The guide holds a card after a pass | Review earlier finished results in `ct status` and `ct show`. Resolve stale exports or [conflicting evidence](harvesting.md#drift-ledger) before requesting another run. |

## WoW closes during CTProbe inventory

Disable CTProbe before logging back in. Do not repeat the 485-query development scan on either client. Keep existing saved variables and the crash report. The Classic Era report is under `_classic_era_/Errors`. Share only a redacted Lua stack if needed. The full report and memory dump can contain private information.

## `ct doctor` exits 1 even though Python and LuaJIT are ready

**Symptom:** `ct doctor` prints `result: collect would find nothing` and exits `1`, even though the `tools:` section at the end says `Python packages: PyYAML and jsonschema found` and prints a path for `luajit`.

**Cause:** Without `--tools`, `ct doctor` exits `1` whenever `ct collect` would find no saved-variables files yet (for example, before your first in-game run or before you point CheckThat at your WoW folder). Its exit code checks saved variables, not your tools.

**Fix:**
- Run `ct doctor --tools` to check only Python, its packages, and LuaJIT. It exits `0` when all are ready.
- If you already ran a plan in WoW, type `/reload` or log out so WoW writes its saved variables, then pass `--wow "/path/to/World of Warcraft"` or set `CT_WOW` in `.ct.env` (see [Point CheckThat at your WoW folder](setup.md#point-checkthat-at-your-wow-folder)).

## Missing LuaJIT or `python3-venv`

**Symptom (LuaJIT):**
- `this command needs luajit, which is not installed. Install it with: ... (ct doctor checks the tools)`
- `luajit: not found. replay, replay-flow, offline, drift, test and coverage --harness need it.`

**Cause:** LuaJIT is not installed or not on your `PATH`.

**Fix:** Install LuaJIT for your system (`brew install luajit` on macOS, `sudo apt install luajit` on Debian/Ubuntu, or `scoop install luajit` on Windows), open a new terminal, and run `ct doctor --tools`.

**Symptom (`python3-venv` on Debian/Ubuntu):**
- `creating the Python environment failed (need Python 3 with venv): ...`

**Cause:** Debian and Ubuntu package Python's `venv` module separately from `python3`.

**Fix:** Run `sudo apt install python3-venv`, then re-run setup ([Set up the tools](setup.md#2-install-the-checkthat-tools)).

## `ct test` finds no TOC file, or skips test files

**Symptom (no TOC):**
- `<folder> has no .toc file with an ## Interface: line for Era (10000-15999) or Forever (16000-19999): run ct test in the addon's folder, or name it`

**Cause:** You ran `ct test` from a repository root whose `.toc` files sit in a subfolder (such as `MyAddon/`), or your TOC only lists a non-Classic interface number.

**Fix:** Pass the addon folder: `ct test MyAddon`. If your tests live outside the addon folder, pass `--tests`: `ct test MyAddon --tests tests`.

**Symptom (TOC names do not share an addon name):**
- `the TOC files in <folder> (...) share no addon name: name them after the addon, such as MyAddon_Vanilla.toc`

**Cause:** Two `.toc` files in the folder have different addon prefixes.

**Fix:** Give every TOC in the folder the same addon prefix (for example `MyAddon_Vanilla.toc` and `MyAddon_Camelot.toc`).

**Symptom (no test files or skipped files):**
- `<folder> has no test_*.lua or *_test.lua: write one (docs/addon-tests.md)`
- `<folder> has <N> test file(s), and none calls ct.test: they are for another runner. Put ct tests in their own files (docs/addon-tests.md)`
- `skipped <N> file(s) that do not call ct.test: ...`

**Cause:** `ct test` only runs `test_*.lua` and `*_test.lua` files that contain the word `ct.test`. Files written for another Lua runner are intentionally skipped.

**Fix:** Name your test files `test_<name>.lua` or `<name>_test.lua` inside `<addon>/tests/` (or your `--tests` folder), and register tests with `ct.test("...", function(ctx) ... end)`. If a helper registers tests for you, mention `ct.test` in a comment in that file so `ct test` picks it up.

## `ct offline` cannot find your TOC or `tocs.<client>`

**Symptom (missing `tocs.<client>`):**
- `the offline block has no tocs.<client>. Its offline.toc is <path>: run without --client to use it, or add tocs.<client>: <path> under offline.tocs`

**Cause:** You passed `--client era`, `--client forever`, or `--client both`, but the plan only defines `offline.toc` and not `offline.tocs`.

**Fix:** Run `ct offline <plan>` without `--client`, or add `tocs:` under `offline:` with both `era:` and `forever:` paths.

**Symptom (TOC leaves folder or fails to open):**
- `toc <path> leaves the addons folder <dir>` (or an error that the TOC file could not be opened)

**Cause:** `ct offline` resolves `offline.toc` (and `offline.tocs.*`) relative to `--addons`. By default, `--addons` is the folder above your current folder when you run an installed toolkit, and the folder above the CheckThat repository when you run a checkout. Paths that escape `--addons` with `..` are rejected.

**Fix:** Pass `--addons .` when running from the folder that holds your addon folder:

```sh
ct offline HelloCT/plans/hello.yaml --addons . --client both
```

**Symptom (no offline block):**
- `the plan has no offline block`

**Cause:** The plan YAML has no `offline:` section.

**Fix:** Only run `ct offline` on plans that define an `offline:` block.

## `Globals read as nil in this run` lists your saved variable

**Symptom:** `ct test` or `ct offline` prints:

```text
Globals read as nil in this run (interface 11509):
  MyAddonDB
```

**Cause:** Your addon checked its saved variable (for example `MyAddonDB = MyAddonDB or {}`) on a first load when no saved value existed yet. This report is advisory and never fails a run; it helps you spot typos in global names or missing APIs.

**Fix:** Ignore your own saved variable on a fresh-load test. If you see an unexpected name (such as a misspelled WoW API), fix the typo in your Lua code. To test with existing saved data, pass `savedVariables` in your `ct.test` options or `offline:` block.

## Insecure scripts exceeded the execution limit

If the game names CheckThat, save the report from `/ct log` before reloading. Include whether a run was open and the time of the warning. Keep the matching General.log lines for review. A warning without a stack cannot identify which call used the time.

## Steps stuck `unverified`

**Symptom:** You clicked **Pass** in game (or waited on an automatic step), and the step recorded `unverified` with a reason such as:
- `no new log lines (is debug on?)`
- `no matching log line`
- `no matching fact`
- `log position missing (the step opened without it)`
- `log rolled over; evidence lost`

**Cause:** CheckThat could not prove a required check from the addon's log or facts:
- The addon's debug logging was off before the step opened.
- The addon's log wording or fact key changed and no longer matches the plan.
- The log filled past its cap and dropped earlier lines before the step ended.
- The log table did not exist yet when the step opened, so CheckThat had no starting position.

**Fix:**
1. Run `ct lines <plan> --addon-src <addon folder>` to check whether every asserted log line and fact key still exists in your addon's source.
2. Turn your addon's debug log on in the plan's setup step before running checked steps.
3. Run `ct show <run> <step> --dest evidence` to inspect the exact check rule and new log lines captured for that attempt.
4. For fact checks, confirm your addon calls `CheckThat.Report` while a run is open and that `logs.facts` points to `CheckThatDB` (`global.facts`).

## CheckThat did not receive the test error

**Symptom:** `/ct checkerrors` says that CheckThat did not receive the test error, or `/ct log` shows `coverage: unconfirmed` or `coverage: blocked`.

**Cause:** Another addon's error handler can keep errors to itself. `unconfirmed` alone only means that no error has reached CheckThat yet in this session.

**Fix:** Type `/ct checkerrors`. If CheckThat does not receive the test error, disable other error handling addons, type `/reload` and check again. Do not rely on "no Lua error" checks until it succeeds.

## Missing Run button on a step card in WoW

**Symptom:** A step lists commands, but the card shows no **Run** button.

**Cause:** CheckThat omits or hides the **Run** button when any of these is true:
- You are in combat (the button returns when combat ends).
- The step lists more than four commands.
- A command uses a blocked prefix (`/script`, `/run`, `/dump`, `/console` except `scriptErrors 0|1`, `/macro`, `/logout`, `/quit`, `/camp`, or a game debug tool).
- Your addon's slash prefix is missing from the plan's `commands:` list, or WoW could not confirm that your addon owns that slash command. A standard `SLASH_MYADDON1 = "/my"` registration is found on its own (CheckThat 1.1.0 and later).

**Fix:** Leave combat, keep each step to four commands or fewer, and list your addon's prefixes in `commands:` in the plan. Call `CheckThat.Commands("MyAddon", { "/my" })` when your addon loads only when it registers its commands another way, or for CheckThat 1.0 ([Commands of the addon under test](authoring-plans.md#commands-of-the-addon-under-test)). In game, `/ct log` shows `plan commands offered: ...; not offered: ...`.

## A value from the game is nil in a test

**Symptom:** a test fails with `attempt to index a nil value` or `attempt to perform arithmetic on a nil value` on a value your addon read from the game.

**Cause:** most client functions exist offline but answer nothing. The `answered nothing` lines after the run name each one your addon called.

**Fix:** mock the function in the test, or record it in game: run `ct recordings --suggest MyAddon` (passing your addon folder) for the `/ctp record` lines ([Answered-nothing report](offline-and-recordings.md#answered-nothing-report)).

## An addon file has an escape warning

**Symptom:** `warning: <file>:<line>: Lua 5.1 reads \M as the letter M, LuaJIT rejects the file.`

**Cause:** the string holds a backslash before a letter with no escape meaning, such as `"Interface\Icons\X"`. The game reads it as the letter and drops the backslash, so the path is probably wrong in game too.

**Fix:** write `\\` (or `/`) where you meant a path separator. The file still loads offline, with the string the game makes.

## The run stops because Blizzard's UI code is not set up

**Symptom:** `ct test`, `ct offline`, `ct check-plan` or `ct verify-addon` stops with `offline level 10 runs Blizzard's own UI code, and the code for era is not set up` (or `offline level 11 ...`), or an explicit `--ui-source` run says `CT_UI_SOURCE_ERA` / `CT_UI_SOURCE_FOREVER` is not set.

**Cause:** `ct test` runs level 11 by default, which requires Blizzard's own UI code (just like level 10). CheckThat cannot ship that code. In addition, passing `--ui-source` explicitly validates `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER` pins and does not fall back to the default `~/.cache/checkthat/ui` folder.

**Fix:**
- Run `ct setup --ui-source` once (needs LuaJIT, Git, and network access). Run it again after a toolkit upgrade with a new game version.
- For explicit `--ui-source` runs, export `CT_UI_SOURCE_ERA` and `CT_UI_SOURCE_FOREVER` (or add the lines `ct setup --ui-source` prints to `~/.checkthat.env` / `.ct.env`).
- To run without Blizzard's UI code, set `level = 9` in the test and `level: 9` in the plan's offline block. `CT_TEST_LEVEL=9` overrides the level for `ct test` and `ct check-plan`, but `ct verify-addon` ignores it unless tests declare `level = 9`.
- When the message says a copy is modified or has the wrong commit, delete that folder and run `ct setup --ui-source` again.

## Missing libraries listed in `.pkgmeta`

**Symptom:** `ct test` or `ct check` fails with `Missing libraries: ... .pkgmeta lists them as externals and git does not fetch externals`.

**Cause:** Your addon's TOC or `embeds.xml` loads libraries declared under `externals:` in `.pkgmeta`, which a plain `git clone` does not download.

**Fix:** Fetch the external libraries into the addon folder before running `ct test` (for example with your packager or a CI cache step), or test against a staged package folder that includes the libraries.

## Tests are slow, wait on slots, or time out

**Symptom:** a `ct test` run takes a long time, prints `N of N test slots are in use`, stops with a 300-second timeout, or reports that the test runner hangs.

**Fix:**
- **Find slow files:** run `ct test --timing` to print each file's time, client loads, reloads, and frame steps, and to see when file state forces serial execution ([Fast test start and cache](addon-tests.md#fast-test-start-and-cache)).
- **Check shared slots:** all test runs on one computer share a slot limit. Run `ct slots` to see the limit, free memory, load, and active runs, or set `CT_SLOTS=N` or `CT_SLOTS=off` ([Share one computer](addon-tests.md#share-one-computer)).
- **Raise the per-test limit:** each test stops after 300 seconds by default. Set `CT_TEST_TIMEOUT` in seconds (for example `CT_TEST_TIMEOUT=900`; [Time and script limits](addon-tests.md#good-to-know)).
- **Compare without the prepared client or cache:** set `CT_ZYGOTE=0` (older sharing mode), `CT_FORK=0` (fresh load per test), or `CT_CACHE=0` (no compiled cache) to isolate a runner or cache problem ([Fast test start and cache](addon-tests.md#fast-test-start-and-cache)).

## A test passes or fails differently at the newest level

**Symptom:** after updating the tools, `ct test` or an offline block at `level: 7`, `level: 8`, `level: 9`, `level: 10` or `level: 11` behaves differently.

**Cause:** level 7 answers as the game does ([What the fake client models](addon-tests.md#what-the-fake-client-models)):
- A function inside a measured game table (`C_GameRules.IsGameRuleActive`, `Settings.*`) returns nothing until you mock it.
- `ctx.advance` runs `OnUpdate`, and `ctx.combat` fires `PLAYER_REGEN_DISABLED` and `PLAYER_REGEN_ENABLED`. A `[combat]` state driver applies in the same `ctx.combat` call, after your handlers, as in the game.
- `Click()` runs `OnClick` on a hidden button, a tooltip line reads nil after `ClearLines` or `Hide`, and `IsEventRegistered` is false after `RegisterAllEvents` alone, as in the game.
- `debug` is nil in addon code.
- `date()` reads the virtual clock in UTC.

Level 8 also changes:
- Functions that answered nothing now have default answers (`UnitGUID("player")`, `GetCVar`, `C_AddOns.GetNumAddOns`, the Settings API), and frame methods answer their documented types. A test that expected `nil` from one of them sees the default.
- A key that is no method of a widget reads `nil` instead of a function.
- The addons your TOC names in `## Dependencies` load first and must be beside your addon folder; a required one that is missing fails the load.
- Your XML frames are made, and their `OnLoad` runs.

Level 9 also changes:
- Documented game functions that previously returned nothing now return typed defaults (`0`, `false`, `""`, or `nil`). The answered-nothing list marks each call `(typed default)`. Tests that expect `nil` now see the default.
- An idle character starts with a 16-slot backpack and no skill lines.
- A timer created inside a timer callback (even with 0 seconds) runs on the next frame.
- An addon's virtual `<Font>` creates a named font object. Census child keys are frames, and unknown templates log a warning.

Level 10 also changes:
- Every load runs Blizzard's own UI code (`ct setup --ui-source`).
- `CreateFrame` raises on an unknown template instead of warning, unset keys on Blizzard frames read `nil`, and addon errors reaching the error handler fail the test unless `failOnError = false`.

Level 11 (current default) also changes:
- Requests such as vendor purchases go through the shared server and reply later (`ctx.settle()` or `ctx.advance` delivers them). An addon that reads money or bags before the reply fails.
- On WoW Forever, `UnitGUID` and `UnitName` return secret values for non-group units in a party or raid dungeon (`secrets = false` turns this off). See [Level 11](addon-tests.md#level-11).

**Fix:** mock what your addon needs from the game, wait for server events and check `issecretvalue` where required, pass `{ level = 9 }` (or `10`, `8`, `7`) to `ct.test` for tests that expect older answers, set `CT_TEST_LEVEL=10` or `CT_TEST_LEVEL=9` for `ct test`, or keep an offline block at its older `level` until you update it ([Older offline levels](offline-and-recordings.md#older-offline-levels)).

## Version-mismatch and stale-plan warnings

**Symptoms:**
- `ct doctor`: `warning: installed CheckThat <A>, checkout <B>: copy this checkout's CheckThat folder to <path> before a run`
- `ct report`:
  - `warning: run <id> tested addon version <A>, not the expected <B>: its results do not count for that build`
  - `warning: run <id> was written by CheckThat <A> but these tools are <B>: reinstall the skill if the report looks wrong`
  - `warning: run <id> used plan <digest1>, the plan file is <digest2> now: edits since that run are untested`
- `ct validate` or `ct compile`: `<step>: accepts <old>; the addon is <new> (<toc>): raise the version step's value to <num>`

**Cause:** The copy of your addon, your plan, or CheckThat that ran in WoW does not match the version currently on disk.

**Fix:**
- Copy your updated addon into `Interface/AddOns/`, type `/reload`, and rerun the plan.
- After editing a plan YAML, recompile it with `ct compile`, re-import it in WoW, and run again.
- When you bump `## Version:` in your TOC, update the version step's minimum value in your plan.
- Keep your in-game `CheckThat` addon and your installed CheckThat toolkit on the same version.

## Installed-copy evidence folder warning

**Symptom:**
- `warning: these tools are an installed copy, and an update replaces its evidence folder (<path>). Pass --dest with a folder of your own to keep the evidence`

**Cause:** You ran `ct collect`, `ct status`, `ct report`, or another evidence command from a toolkit zip or Claude Code plugin without passing `--dest`.

**Fix:** Pass `--dest evidence` (a folder in your own workspace, listed in `.gitignore`):

```sh
ct collect --plan plans/myaddon.yaml --dest evidence
ct status --dest evidence
ct report --dest evidence
```
