# CheckThat — Which command proves what

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

CheckThat combines fast fake-client tests with real in-game plans and evidence reports. Pick the fastest command that can prove what you need, and reserve live WoW runs for what only the real game client can show.

For a working example, [verify a behavior, test a deliberate defect and hand off a visual check](verification.md).

## Workflow ladder

1. **Edit loop (`ct test`):** Run Lua tests after every edit (`ct test MyAddon --confidence`). Add `--render DIR` when changing UI layout.
2. **Pre-handoff gate (`ct check` / `ct check-plan`):** Run `ct check MyAddon plans/myaddon.yaml --strict` (or `ct check-plan --visual` for format 2 plans) before asking a tester to log in.
3. **In-game check (`/ct`):** Import `build/<plan>.ct` in WoW, run only the checks that need the live client, and `/reload` to save.
4. **Evidence & regressions (`ct collect` -> `ct report` / `ct diff` / `ct trend` / `ct drift`):** Collect saved runs, verify health, compare builds, and check offline-vs-live agreement.

## Decision table

| What you want to prove | Command | Needs WoW? | Needs LuaJIT? |
| --- | --- | --- | --- |
| Start the tests of an addon that has none | `ct init ADDON` | No | Yes |
| Your addon's Lua logic, events, frames, saved variables, mocks, and CheckThat integration work on Era and Forever | [`ct test`](addon-tests.md) | No | Yes |
| See where test time goes when a test file is slow | [`ct test --timing`](addon-tests.md#run-ct-test) | No | Yes |
| Check simulation assumptions and per-claim coverage (`HIGH`, `PARTIAL`, `LOW`) | [`ct test --confidence`](verification.md#behavioral-confidence-and-claim-types) (`--confidence-min`) | No | Yes |
| Check whether your `ct test` suite catches single-line code edits | [`ct mutate`](verification.md#mutation-testing-ct-mutate) | No | Yes |
| Check shared test slots, free memory, and load on this computer | [`ct slots`](addon-tests.md#share-one-computer) | No | No |
| Download or verify Blizzard's UI code for offline levels 10 and 11 | [`ct setup --ui-source`](offline-and-recordings.md#run-blizzards-own-ui-lua-optional) | No | Yes |
| Every required scenario and named assertion ran on each selected client | [`ct test --require-scenarios`](verification.md#require-specific-outcomes) | No | Yes |
| The expected assertion caught a known regression | [`ct verify-addon --faults`](verification.md#break-the-counter-in-a-copy) | No | Yes |
| Pinned stock UI providers loaded for the selected builds | [`ct test --ui-source`](verification.md#use-blizzard-ui-code) | No | Yes |
| Review offline widget states and drive a paused test in a browser | [`ct test --render` and `--live`](visual-setup.md#optional-browser-review) | No | Yes |
| Check simulated text fit, visible controls, and callback delivery from a browser click | [`ct check-plan --visual`](visual-setup.md#run-your-first-rendered-plan) (version 2 plan) | No | Yes |
| Run every handoff step for a plan with one verdict (add `--strict` for CI, `--report FILE` for a summary page) | `ct check ADDON PLAN` | No | Yes |
| Check an [instrumented plan and its route](verification.md#check-a-plan-before-handoff) before handoff | `ct check-plan` | No | Yes |
| Verify both clients with [offline and live evidence](verification.md#verify-both-clients) | `ct verify-addon ADDON PLAN --expect-version VERSION` | Full check only | Yes |
| Your YAML plan is valid and its version step matches your TOC | `ct validate` | No | No |
| Convert a Markdown test checklist into starter plan YAML | [`ct from-md`](authoring-plans.md#workflow) | No | No |
| Your plan's scripted offline checks, mocks, and recordings pass in the fake client | `ct offline` | No | Yes |
| Your plan's steps flow cleanly on both clients without dead ends | `ct replay-flow` | No | Yes |
| Every log line and fact key your plan asserts appears in your addon's Lua source | `ct lines` | No | No |
| A `!CT1!` plan string is ready to paste into `/ct import` | `ct compile` | No | No |
| Inspect the raw JSON inside a `!CT1!` plan or results string | [`ct decode`](results-format.md) | No | No |
| Convert a WoW `SavedVariables/*.lua` file directly into JSON | [`ct sv2json`](harvesting.md) | No | No |
| Your addon works in the live game (UI layout, protected buttons, combat, real WoW APIs) | `/ct import` and `/ct` in WoW | Yes | No |
| Saved runs and screenshots from WoW are copied and readable | `ct collect`, `ct status` | After a run | No |
| Import a tester's shared `/ct export` string into your evidence folder | [`ct import-results`](harvesting.md#collect-check-and-report) | After a run | No |
| Pass, fail, and unverified results in Markdown, JSON, or JUnit XML | `ct report`, `ct show` | After a run | No |
| Explore collected runs interactively in your terminal | `ct browse` | After a run | No (needs Textual) |
| Compare two finished runs for regressions, or track flaky steps over time | `ct diff`, `ct trend` | After a run | No |
| Check whether your offline predictions agree with real in-game runs | `ct drift` | After a run | Yes |
| List drifting steps and suggest `/ctp record` commands for them | [`ct capture-drift`](harvesting.md#drift-ledger) | After a run | Yes |
| Re-judge a plan's log and fact checks against a saved-variables fixture or collected run | `ct replay` | No (uses saved data) | Yes |
| Find slash commands, settings, or spec requirements no plan or unit test covers | `ct coverage` | No (optional `--evidence`) | Only with `--harness` |
| Capture real WoW API return values to replay as offline mocks | `/ctp record` + `ct recordings` | Yes (once to record) | No |
| List the `/ctp record` lines for the calls your tests saw answer nothing | `ct recordings --suggest FOLDER` | No | Yes |
| Check Python, LuaJIT, and where `ct collect` looks for saved variables | `ct doctor --tools`, `ct doctor` | Only without `--tools` | No |

## Glossary

- **Plan:** A YAML file that lists the steps a tester runs in WoW, the evidence CheckThat checks for each step, and an optional offline block.
- **Plan string:** A compressed `!CT1!...` string created by `ct compile` that you paste into `/ct import` in WoW.
- **Step:** One check inside a plan: what the tester does, what they expect to see on screen, and what CheckThat verifies.
- **Auto / manual:** A `manual` step waits for the tester to click Pass, Partial, Fail, or Skip. An `auto` step records its own result as soon as its checks pass or fail (or its timeout expires); a tester's click still wins. (An `async` step is evaluated immediately when the run starts.)
- **Evidence:** Objective data CheckThat reads while a step is open: addon debug log lines, reported facts, game-state probes, and Lua error counts.
- **Verdict:** The outcome recorded for a step (`pass`, `partial`, `fail`, `skip`, `unverified`, `inapplicable`, `pending`, or `deselected`).
- **Pass / fail / unverified / contradicted:**
  - **Pass:** The step succeeded and every required check passed.
  - **Fail:** The tester marked the step failed, an auto step failed a check, or a required check contradicted a tester's pass.
  - **Unverified:** The tester clicked Pass (or an auto step checked), but required evidence was missing or could not be proved (for example, no matching log line appeared or debug logging was off).
  - **Contradicted:** A required check explicitly failed even though the tester clicked Pass or Partial. Reports classify a contradicted step as `fail`.
- **Fact:** A named value your addon sends during a run with `CheckThat.Report("MyAddon", "key", value)`. A plan checks facts directly without parsing free-form log text.
- **Entry:** A function your addon registers with `CheckThat.Entry("MyAddon", "name", fn)` so a plan step or an offline block can call it and check its return value.
- **Offline block:** An optional `offline:` section in a plan YAML that loads your addon's TOC in the fake client, mocks WoW APIs, fires events, and checks return values with `ct offline`. `ct compile` removes it before sending the plan to WoW.
- **Offline level:** A number (`1` to `11`) in `offline.level` or `ct.test` options that sets how closely the fake client matches the game (default `11` in `ct test`). See [Offline levels, shared server, and secret values](offline-levels.md).
- **Recording:** Real WoW API return values captured in game with CTProbe (`/ctp record`) and converted by `ct recordings` into JSON files that `ct test` and `ct offline` replay as mocks.
- **Era vs Forever:** The two WoW Classic clients CheckThat models. **Classic Era** (`era`, `_classic_era_`, TOC interface `10000`–`15999`, `_Vanilla.toc` / `_Classic.toc`) and **WoW Forever** (`forever`, `_forever_`, TOC interface `16000`–`19999`, `_Camelot.toc`).

## What CheckThat does not do

- It never runs plan text as code.
- In game it reads the real WoW API. Only `ct test` and `ct offline` replace calls with mocks or recorded answers ([Offline plan checks and recordings](offline-and-recordings.md#check-addon-code-offline)).
- It never sends input. Every protected action stays a real click or keypress by the player.

## Better with: optional addons

CheckThat needs no other addon. These optional addons improve it when installed, and everything still works without them:

- **BugGrabber.** When BugGrabber holds the error handler, CheckThat reads its error counts and stored stack instead of setting its own handler. Without it, CheckThat sets its own. See [Feature reference](features.md).
- **BugSack.** Displays the same Lua errors with full call stacks and local variables. CheckThat keeps only a short stack and never stores locals.
- **The addon under test.** Its debug log and facts provide the evidence for a plan. CheckThat itself has no required dependencies and lists only BugGrabber under `OptionalDeps`.

## Environment variables

See [Environment variables and `.ct.env`](setup.md#environment-variables-and-ctenv) for `CT_WOW`, `CT_UI_SOURCE_ERA`, `CT_UI_SOURCE_FOREVER`, `CT_TEST_LEVEL`, `CT_TEST_TIMEOUT`, `CT_SLOTS`, and cache settings.

## Stable commands

From 1.0 these `tools/ct.py` commands keep their arguments and output backward-compatible: changes are additive. `doctor --tools`, `-o` and `--out` creating missing folders, and the installed-copy `--dest` warning (on stderr) are such additions. Each JSON output and each JSON file written for a reader carries a whole-number `"format"` starting at `1`. Reports raise `"format"` when additive report sections or keys are introduced (for example, `ct test --format json` uses formats `1`–`11`, `ct drift` and `ct check-plan` use `1`–`2`, and `ct verify-addon` writes format `20`), while keeping existing keys unchanged so readers can safely ignore keys they do not recognize.

- `validate`
- `compile`
- `coverage`
- `replay`
- `init`
- `check`
- `check-plan`
- `verify-addon`
- `offline`
- `replay-flow`
- `lines`
- `decode`
- `from-md`
- `sv2json`
- `collect`
- `doctor`
- `drift`
- `capture-drift`
- `report`
- `show`
- `browse`
- `status`
- `import-results`
- `diff`
- `trend`
- `setup`
- `recordings`
- `test`
- `mutate`
- `slots`

`census`, `census-diff`, `drift-total`, `shapes`, `values`, `gaps`, `behavior` and `visual` are maintainer tools (see [Maintain CheckThat](maintaining.md#verification-internals-report-formats-and-calibration)). Their help starts with "maintainer tool, output may change". Use `check-plan --visual` as the author handoff gate and `visual` for preview baseline comparisons. Keep the toolkit version in CI and local author sessions in sync because these tools' report formats and options may evolve. The census manifests and the recordings have their own `format`. `from-md` writes a plan and `sv2json` prints saved variables as they are, so their output follows the plan format and the game's data. `decode` prints the plan or run as it is, and those carry `ct` and `formatRev` ([Results format](results-format.md)). The evidence folder's bookkeeping file `refused.json` is not a promise. `sv2json` and the reader inside `collect` give the same JSON: a table is an array only when its surviving keys are exactly 1 to N, a string key beats a number key with the same text (`["1"]` over `[1]`), and a bytecode file does not load.
