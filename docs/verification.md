# CheckThat — Verify an addon on both clients

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

**Start with a behavior that would make you hold a release.** For a bag counter, two updates must leave the count at two. For a scrolling list, the row you picked must still be visible after a reload. The first question can be answered offline. The second needs a player to check the actual label.

| What you need | Where to start |
| --- | --- |
| Run a first test without WoW | [Quick Start](getting-started.md) |
| Prove the tests exercise a required behavior | [Name the expected outcomes](#name-the-expected-outcomes) · [Require specific outcomes](#require-specific-outcomes) |
| Understand `HIGH` / `PARTIAL` / `LOW` and claim types | [Behavioral confidence and claim types](#behavioral-confidence-and-claim-types) |
| Test a known failure without editing the addon | [Break the counter in a copy](#break-the-counter-in-a-copy) · [Author-selected faults](#check-that-a-test-catches-a-known-defect) |
| Measure how well your test suite catches code edits | [Mutation testing (`ct mutate`)](#mutation-testing-ct-mutate) |
| Use the game's UI code or find a simulation assumption | [Check what supplied the answer](#check-what-supplied-the-answer) |
| Check a plan against the addon and cut extra trips | [Check a plan before handoff](#check-a-plan-before-handoff) |
| Test what the addon draws or where a click lands | [First browser check](visual-setup.md) · [Verify the rendered handoff](#verify-the-rendered-handoff) |
| Verify both clients and hand off remaining checks | [Verify both clients](#verify-both-clients) · [Hand off a visual check](#hand-off-a-visual-check) |
| Turn a failed value into a repeatable test | [Replay a discrepancy](#replay-a-discrepancy) |
| Integrate with an existing project | [Repository and CI layout](adopting.md) · [Coding agent procedure](agent-integration.md#procedure) |

## Use the cheapest stage that can prove it

Prove each outcome once, at the first stage that can. Move on only with what is left.

| Stage | Use it for | Run it |
| --- | --- | --- |
| Offline: `ct test` | Logic, events, saved settings, both clients, errors, combat blocks | After every edit. Add `--name` for one test, `--watch` to rerun on save, and `--timing` when a file is slow ([Run `ct test`](addon-tests.md#run-ct-test)). |
| Browser: `ct test --render` | Layout, clipping, colors, whether a player can reach a button | When the look of a screen changes. Skip it when no screen changed. |
| Plan check: `ct check-plan` | Whether the plan, its steps and its tests agree | Once, before you send the plan. |
| In game: `/ct` | Client rendering, real servers, other players, feel, open measurements | Only for the steps the plan check leaves open. |

`ct check ADDON PLAN --report report.md` also writes one page to share: offline, browser and game results for each client, and the open points. Add `--dest EVIDENCE` with the folder of `ct collect`. Only a game run of the same plan and addon version counts. The page uses the results of the check itself, so the tests do not run again. The page has no character names. Without the game's fonts, add `--visual-profile synthetic` (note: synthetic mode strips `Fonts\FRIZQT__.TTF` only; to pass `--art` or `--wow`, run `ct check-plan --visual` directly because `ct check` does not accept `--art` or `--wow`).

`ct check ADDON PLAN` runs `validate --strict`, `compile`, `lines`, `ct test`, `check-plan` and `verify-addon --offline-only` (passing `--faults ADDON/tests/faults.json` if present) in order. It stops at the first failure (including any `ct validate` warning). It skips `ct test` when `check-plan` runs the tests. It skips `verify-addon` when the addon lacks a TOC or scenarios for one client.

In CI, add `--strict`. A log line or fact key that the source lacks, a missing required scenario and a skipped stage then fail the check. A stage that does not apply to the addon shows `n/a` and passes: the plan stages without a plan, and `verify-addon` for an addon with a TOC for one client only. `--strict` also wants at least one test for each client that the addon has a TOC for. `--tests DIR` names a tests folder outside the addon, with its `scenarios.json` when there is one. Without a plan, those are the tests that count. With a plan, they run in the `test` stage, and `check-plan` and `verify-addon` still read `ADDON/tests/`.

`check-plan` and `verify-addon` end with one line, such as `PLAN CHECK PASSED. 2 cards still need a live run.` or `OFFLINE FAILED:` and the first cause.

A later stage does not repeat an earlier one. If a tester finds a fault, [replay it offline](#replay-a-discrepancy) first, then fix it.

## Start from a known toolkit

Run `ct doctor --tools`. Use **1.9.0** or a compatible newer toolkit for these examples. Run `ct setup --ui-source` once so offline level 11 has Blizzard's UI code ([Run Blizzard's own UI Lua](offline-and-recordings.md#run-blizzards-own-ui-lua-optional)); HelloCT and SampleAddon tests run at level 11 by default. An older download may lack these commands. When reviewing an unreleased change, use the tools and examples from the same [development checkout](setup.md). The in-game addon alone does not install the CLI.

Run these examples in a writable folder containing copies of [HelloCT](../examples/HelloCT/README.md) and [RowCheck](../examples/RowCheck/README.md) from the toolkit's `examples/` directory. Keep generated files outside the installation. Use only trusted addons and hooks. Tests execute local Lua.

## Name the expected outcomes

```sh
ct test HelloCT --require-scenarios HelloCT/tests/scenarios.json
```

Look for **4 of 4 verified**. The same two scenarios must pass on Classic Era and Forever. Follow one from the test to the report.

1. In [test_bags.lua](../examples/HelloCT/tests/test_bags.lua), the test named `bags` sends two `BAG_UPDATE` events and checks the count after each.
2. In [scenarios.json](../examples/HelloCT/tests/scenarios.json), each client requires those two check labels and the event sequence. The simulator supplies `ADDON_LOADED`. The test supplies both bag events.
3. If someone deletes the second assertion, the Lua callback can still finish. The required scenario fails with a missing check. A missing client, filtered case or duplicate ID also fails the gate.

To adapt this pattern, add a stable `scenario` ID to a test, name the checks that prove the outcome and list them for each supported client. Start with one critical path. See [test options and reports](addon-tests.md#run-ct-test).

**Read confidence separately.** `HIGH` means the runner found no listed simulation problem. Even an empty callback can earn it. The lines under **What this result covers** say which [types of claim](#behavioral-confidence-and-claim-types) the tests touched. A required scenario checks what ran. A deliberate defect tests whether the assertion can catch the wrong outcome.

### Require specific outcomes

Give each test a stable `scenario` ID and list its expected assertion labels by client in `tests/scenarios.json`:

```json
{
  "era": {"bags": ["bag updates", "bag updates after a second one"]},
  "forever": {"bags": ["bag updates", "bag updates after a second one"]}
}
```

For a critical event path, replace the label list with an object requiring an `eventSequence` (using event names from that client's catalog):

```json
{"checks": ["bag updates", "bag updates after a second one"],
 "eventSequence": ["ADDON_LOADED", "BAG_UPDATE", "BAG_UPDATE"]}
```

To distinguish how an event arrived, specify `source` (`"injected"` for `ctx.fire`, `"simulator"` for load/reload/combat/character/state/server delivery; plain strings accept either):

```json
{"checks": ["combat recovery"],
 "eventSequence": [{"event": "BAG_UPDATE", "source": "injected"},
                   {"event": "PLAYER_REGEN_ENABLED", "source": "simulator"}]}
```

- **What counts as a delivery:** An addon handler, its `OnEvent` hook, a `hooksecurefunc`-wrapped listener (and post-hooks that complete without error), a registered map provider's addon `OnEvent`, or a game event forwarded by `EventRegistry` (direct `EventRegistry:TriggerEvent` is local only). Only the target addon's own load counts for `ADDON_LOADED`. Registration alone, test listeners, and failed dispatches do not count.
- **Payload validation:** Level 9+ checks event argument counts and types (primitives, unit tokens, cast bar IDs, voice IDs, timestamps, money, file IDs, numeric enums, outer tables, spell names/IDs, nameplate tokens, follower IDs, texture kits). Registration-only catalog entries, unknown field types, or a `nil` required GUID record `eventPayloads.EVENT_NAME` in `chosenDefaults` and cap confidence at PARTIAL.
- **Assertion label rules:** Labels match the final string argument of `ctx.eq`, `ctx.same`, `ctx.ok`, and `ctx.raises(fn, text, label)`. Every required scenario needs exactly one passing test per listed client. If a labeled assertion fails (even if caught later) or an error formatter throws, that label stays unverified. For `ctx.raises`, pass a callable and match text in the error message itself (not just the filename, line number, or traceback). For `ctx.same`, both tables must store the same raw keys (`__index` defaults do not prove stored fields; check effective values with `ctx.eq`).
- **Per-scenario fidelity & exit codes:** With `--require-scenarios`, each matched scenario reports `fidelity` (`chosenDefaults`, `typedDefaults`, `unmodeledStubs`, `uiSourceErrors`, `guessedKeys`, unexplained `nilReads`, `mockAnswers`, `measuredCalls`) and `failedCheck` when stopped by a required assertion. A skipped, filtered, missing, duplicated, failed, or unchecked scenario exits `1` (invalid input exits `2`). JUnit records `scenario.<client>.<id>` and `confidence.<client>`.

### Test an expected absence

Use `expectedAbsent` when an addon probes a missing client API or optional dependency and selects a fallback. Declare the global under the client and scenario in `tests/scenarios.json` mapped to a required assertion label:

```json
{
  "era": {
    "bags": {
      "checks": ["stock bags selected"],
      "expectedAbsent": {"OptionalBags": "stock bags selected"}
    }
  }
}
```

When an optional addon's global differs from its folder name, name the `provider` folder (listed in `## OptionalDeps`, not installed beside the addon) and a Lua `source` file (relative to the scenario file; read as text, never executed) that assigns the global:

```json
"expectedAbsent": {"MyAddon_Prices": {"check": "no price data", "provider": "MyAddon_Data", "source": "fixtures/prices.lua"}}
```

The level 9+ runner verifies that addon code read the missing global before the named assertion passed and that the global stayed absent until then. Look for accepted names in `confidence.<client>.expectedAbsent` and gaps in `unverifiedAbsences` (JSON format 10). See [guarded global reads](contracts.md#guarded-global-reads).

## Behavioral confidence and claim types

Pass `--confidence` (and optionally `--confidence-min LOW|PARTIAL|HIGH`) to `ct test` to grade each client:

| Verdict | When `ct test --confidence` assigns it |
| --- | --- |
| **`UNTESTED`** | Zero tests ran for that client. |
| **`LOW`** | Any test failed, any error reached the error handler (`handledErrors`), or any level 9 state violation occurred (blocked combat/protected action, frozen table write, disallowed secret key). |
| **`PARTIAL`** | All tests passed with no `LOW` triggers, **and** at least one limitation occurred: `uiSourceProviders == 0`, `uiSourceErrors`, `unmodeledStubs`, `unverifiedAbsences`, unexplained `nilReads` (outside `freshSavedReads` and `expectedAbsent`), `guessedKeys`, unmatched `mockAnswers`, `typedDefaults`, or `chosenDefaults` (including `inferred.*` and `serverRules.*`). |
| **`HIGH`** | All tests passed with none of the `LOW` or `PARTIAL` triggers above. |

### What this result covers (static claim-type scanner)

Alongside the overall grade, `ct test --confidence` prints a per-claim grade (`NOT_CHECKED`, `LOW`, `PARTIAL`, or `HIGH`, capped by the overall grade and each claim type's offline ceiling; see [What each kind of test can prove](coverage.md#what-each-kind-of-test-can-prove)). CheckThat scans the source text of the executed test file (not helper files or addon source) for these patterns:

| Claim type | Offline ceiling | What marks it as checked in the test file |
| --- | --- | --- |
| **Logic and saved data (`logic`)** | `HIGH` | Always checked when at least one test ran. |
| **Layout and click areas (`layout`)** | `HIGH` | `ctx.moveCursor(...)` or widget geometry methods (`:GetWidth`, `:GetHeight`, `:GetSize`, `:GetLeft`, `:GetRight`, `:GetTop`, `:GetBottom`, `:GetCenter`, `:GetRect`, `:GetScaledRect`, `:GetBoundsRect`, `:GetPoint`, `:GetPointByName`, `:GetStringWidth`, `:GetStringHeight`, `:GetUnboundedStringWidth`, `:GetWrappedWidth`, `:GetHitRectInsets`, `:IsMouseOver`). |
| **Drawing (`drawing`)** | `PARTIAL` | Appearance getters (`:GetTextColor`, `:GetShadowColor`, `:GetShadowOffset`, `:GetFont`, `:GetFontObject`, `:GetTexture`, `:GetAtlas`, `:GetTexCoord`, `:GetVertexColor`, `:GetBlendMode`, `:GetDrawLayer`, `:GetAlpha`, `:GetEffectiveAlpha`, `:GetBackdrop`, `:GetBackdropColor`, `:GetBackdropBorderColor`, `:GetStatusBarColor`, `:GetStatusBarTexture`, `:IsDesaturated`). Always inspect in the browser preview and then in WoW. |
| **Event order and timing (`events`)** | `PARTIAL` | `ctx.fire(...)`, `ctx.advance(...)`, `ctx.settle(...)`, or `ctx.combat(...)`. |
| **Server answers (`server`)** | `PARTIAL` | `ctx.settle(...)`, `ctx.server.plan(...)`, `ctx.server.act(...)`, `ctx.server.log(...)`, `ctx.state(...)` with arguments, any `mockAnswers`, or any `serverRules.*` in `chosenDefaults`. |

### Measured answers and attribution

Use `ct test MyAddon --confidence --require-current-measurements` to reject nearest template matches, redacted answers, stale or unknown source builds, and inconsistent totals on measured calls attributed to addon code. Each attributed measured call is counted once by argument match (`exact`, `derived`, `nearest`), source build (`current`, `stale`, `unknown`), and optional `redacted` flag (overlapping the match/build counts). LuaJIT can hide the caller across tail calls—if an attributed call is missing, assign the API result to a local variable before returning it.

## Break the counter in a copy

```sh
ct verify-addon HelloCT HelloCT/plans/hello.yaml --expect-version 0.1.0 --offline-only --faults HelloCT/tests/faults.json --out build/offline.json --handoff build/review
```

This command runs more slowly than `ct test`. The original must pass. Then the verifier changes temporary copies and checks that each failure reaches the named assertion with the expected diagnostic.

| Defect in [faults.json](../examples/HelloCT/tests/faults.json) | What the test must catch |
| --- | --- |
| `stuck-count` | The second update leaves the count at one. |
| `wrong-reset` | The first report after reset still says one. |

Open `build/offline.json`. Check both `clients.era` and `clients.forever`. Each should report two exercised scenarios and two `detected` entries under `workflow.authorFaults`. The shared `seeds` check the toolkit. They cannot replace a regression case for your addon.

An offline success has `offlinePassed: true` and `verified: false`. The guide in `build/review/guide.txt` may say the client calibration is incomplete because you supplied no live samples. No game session is needed to finish this exercise. Use a fresh handoff directory for another run.

### Check that a test catches a known defect

Use `ct verify-addon --faults FILE` (or `ct check-plan --faults FILE`, or auto-discovered `ADDON/tests/faults.json` in `ct check`) to prove a specific assertion fails on a broken copy of your addon. Both `ct check-plan` and `ct verify-addon` cache a passing self-test of the toolkit until the toolkit, LuaJIT, or UI source pins change (set `CT_FRESH_CONTROLS=1` to rerun it immediately). Run only on trusted code.

1. Use `ct mutate ADDON --list` to locate an operator and line. Copy the full original Lua line into `source` (leading/trailing whitespace ignored; the line must occur once and the operator must match once on that line).
2. In a JSON object with `"format": 1`, place each fault under a unique name in `faults` (starting with a letter or digit; `.`, `_`, `-` allowed after).
3. Give each fault a relative addon Lua `file` (forward slashes; rejects symlinks, paths outside the addon, tests, libraries), `source`, `operator`, required `scenario`, required `check` label, and exact `diagnostic` after the file and line number. Optionally set `clients` to `["era"]` or `["forever"]` (both by default).
4. Inspect `clients.<client>.workflow.authorFaults` (`detected` requires the clean scenario and expected failure at the named check) and `scenariosWithoutAuthorFaults`.

## Mutation testing (`ct mutate`)

To measure how many single-line code edits your `ct test` suite catches automatically, run:

```sh
ct mutate MyAddon [--files GLOB ...] [--limit N] [--seed N] [--jobs N] [--timeout S] [--client era|forever] [--format md|json] [--list]
```

- **Operators (9):** `eq` (`==`/`~=`), `cmp` (`<=`/`>=`/`<`/`>`), `andor` (`and`/`or`), `bool` (`true`/`false`), `register` (drops a `RegisterEvent(...)` line), `return-nil` (replaces `return <expr>` with `return nil`), `if-true` (`if true then`), `if-false` (`if false then`), and `reset-count` (`x = x + 1` -> `x = 1`). Strings and comments are masked before matching.
- **File discovery:** Scans `.lua` files under the addon folder, automatically skipping `Libs`, `tests`, `test`, `.git`, `.venv`, `build`, `openspec`, `__pycache__`, dotfiles, and symlinks. Filter with repeatable `--files GLOB`.
- **Execution & scoring:** Runs your suite once cleanly first (exits **`2`** if the baseline fails or times out). Then mutates isolated temporary copies in parallel (`--jobs N`), with a default **`--timeout 60`** seconds per mutant. Use `--list` to inspect candidate sites without running, and `--limit N --seed N` for repeatable random samples. Reports `killed`, `survived`, `timed_out` (counted separately, never as killed), and score `killed / (killed + survived)`.

## Check what supplied the answer

| Report signal | What to do |
| --- | --- |
| `missingChecks` or `failedCheck` | Compare the labels and actual state changes against the scenario file. |
| `PARTIAL` | Read that scenario's `fidelity`. Identify the inferred call, default, event payload or missing template before relying on it. |
| An author fault survives | Make the intended wrong value observable. Verify the clean case and the failing copy again. |
| `workflow.conditional` or `workflow.blocked` | Resolve the listed dependency or collect the specific missing observation. See [diagnostic handoffs](#prepare-the-remaining-player-checks). |

A supplied fixture can test how an addon reacts to a result. It cannot establish that a live client produces that result. The [support rubric](support-rubric.md) explains when a comparison counts. The [fixture guide](fixtures.md) helps you choose inputs.

### Use Blizzard UI code

Default level 11 runs already load Blizzard's UI code from `ct setup --ui-source`. Use `--ui-source` and `--ui-helper` when you want to verify the pinned checkouts explicitly on level 9 tests or `ct verify-addon`. First [prepare the two pinned checkouts](offline-and-recordings.md#run-blizzards-own-ui-lua-optional) with Git. Keep the printed paths in your environment. Return to the folder containing the example addons.

```sh
ct test HelloCT --require-scenarios HelloCT/tests/scenarios.json --ui-source --format json
```

Check `uiSourcePin` and `uiSourceProviders` on **each** client. A count shows that code loaded. If a particular function matters, require it with `--ui-helper NAME` and test its effect. The verifier needs its own `--ui-source` flag. Pinned Lua cannot establish final pixels, hardware input or server decisions.

## Check a plan before handoff

Start with a small foundation plan that exercises the systems every feature needs. Run the same code paths players use. For example, let the real command show an alert, assert the frame is shown and read its text through the addon's entry. Leave the player one question. Does the text fit on screen?

Copy the toolkit's `evals/ct-test-plan/fixtures/SampleAddon` folder beside `HelloCT` in the same writable folder. Try the [foundation example](../evals/ct-test-plan/fixtures/SampleAddon/plans/foundation.yaml) or the [bag counter](../examples/HelloCT/plans/hello.yaml).

```sh
ct check-plan SampleAddon SampleAddon/plans/foundation.yaml --build-dir build/foundation --out build/foundation.json
ct check-plan HelloCT HelloCT/plans/hello.yaml --build-dir build/hello --out build/hello.json
```

The foundation uses one character. Eight cards cover startup, a settings change, persistence after reload, the real alert, its label, dismissal, restoration and a quiet error log. The same [scenario](../evals/ct-test-plan/fixtures/SampleAddon/tests/test_foundation.lua) carries state across the reload. A [fault](../evals/ct-test-plan/fixtures/SampleAddon/tests/faults.json) prevents the alert from opening. A test that accepts that fault blocks handoff.

### Connect cards to tests

Keep a file named `NAME.review.json` next to `NAME.yaml`. It stays outside the game. Use the expanded card IDs, including cases. This extract maps two [foundation cards](../evals/ct-test-plan/fixtures/SampleAddon/plans/foundation.review.json).

```json
{
  "format": 1,
  "cards": {
    "alert": {"place": "here", "scenario": "foundation", "check": "visible", "after": ["loaded"]},
    "display": {"place": "here", "window": "alert", "scenario": "foundation", "check": "text",
                "after": ["alert"], "live": "Confirm the centered label is visible without clipping."}
  }
}
```

- Use `place` for each foreground card. Use `here` if the player can stay put. Name the same `character`, `window` or NPC and `setup` consistently. The character defaults to `main`. Set `action: false` for an automatic read with no player input. Counts measure action cards, so a multi-action card still counts once. Passive checks add no travel.
- List prerequisite IDs in `after`. Capture references also add prerequisites. Keep producers first and restore settings before the final run-wide error check. Group independent checks. Bank, bank, vendor saves one move and one window reopen over bank, vendor, bank. If a purchase requires a second bank visit, depend on the purchase and explain the return in `reason`. Review every flagged repeat, including setup, character changes and reloads. The tool never reorders a plan.
- Put the scenario and its required labels in `ADDON/tests/scenarios.json`. In a [ct test](addon-tests.md) name the scenario and list its card IDs in `predicts`. Start one `ctx.run("start")` per workflow. Exercise the actual handler, command, entry or reload before each distinct named assertion. Use `ctx.slash` for declared addon commands. The checker compares actual facts, logs and entry results at those boundaries. Strict error handling backs the final quiet error check. Never write the expected evidence from the test.
- Add a detecting mutation per critical scenario to `ADDON/tests/faults.json`. All foundation scenarios and, by default, feature scenarios require one. Only a noncritical feature may use `"critical": false`. Use `--scenarios FILE` and `--faults FILE` for alternate manifests.
- Describe the exact observation in `live` for every player verdict. A manual player check with no entry and no required assertion can omit a scenario. Optional diagnostic assertions stay in the import and replay. The report marks the verdict `liveOnly` and gives it no offline credit, even when a named scenario checks the setup. For example, absence of a Lua error cannot prove that a movement key worked. Each client still needs instrumented behavior. Keep the separate required run-wide error check on foundation plans.

### Read the result

When an addon checks for a missing provider, [test its fallback](#test-an-expected-absence) in a required scenario. The same plan's offline block can reuse that evidence for the matching client, build and TOC. Each negative control runs the probe again. Standalone offline runs get no such credit. Use `uncachedItems` to test a cold item cache without supplying mock answers.

Give CI the same command. Supply all plans for one addon in import order to check the whole journey. Use `--expect-version VERSION` for a fixed target, `--ui-source` for verified local UI code or `--hooks FILE` for one plan's trusted replay hooks. The check creates missing imports in `build/`. Recompile stale ones explicitly with `ct compile plans/NAME.yaml -o build/NAME.ct`. Rerun after edits to plans, reviews, tests, hooks, addon or toolkit. An import digest covers the compiled plan only.

For a format 1 plan, exit code `0` and `ready: true` mean the reviewed import passed offline (any failure without `--visual` exits `1`). Format 2 also requires the rendered handoff below. The report separates exact flow replay, real addon tests with their confidence and controls, and outstanding live observations on each client. Inspect any `partialSources` against the source. Rehearsal supplies expected facts and player verdicts. It cannot prove native event delivery or visual correctness. Keep diagnostic results marked unverified.

Use `--category ID` for a subset or `--retry ID` for a retry. Repeat either flag to add steps or categories. For example, add `--retry display --done alert` if the same run already proved the alert is open and it is still visible. Only the label needs another look. A new run needs fresh prerequisites. These options change the suggested route only. All offline checks still run.

### Verify the rendered handoff

For a format 2 plan, include the browser review in the exact-import gate. Keep the existing version 1 review file with scenario, assertion and live observation mappings.

```sh
ct check-plan ADDON plans/rendered.yaml --visual --art /path/to/private/art --out build/visual.json
```

Use your [extracted artwork or matching installation](visual-setup.md#private-artwork). Replace `--art DIR` with `--wow DIR` to read the installation. Reserve `--visual-profile synthetic` for controlled examples such as the [first rendered plan](visual-setup.md). Inspect the report for each client. Check that each required card, target, browser observation and input callback passed at its reviewed checkpoint. A missing, incomplete or failed observation blocks the rendered handoff. The input must hit the bound frame freshly before invoking its one Lua callback. A terminal `ctx.click` cannot establish that hit. Version 1 plans keep their ordinary offline gate. A version 2 handoff requires `--visual`.

With `--out build/visual.json`, the tool also writes `build/visual.junit.xml`. Keep the JSON and any diagnostic crops private. Under `--visual`, exit `0` means the requested checks passed, `1` reports a regression, `2` an invalid request or infrastructure error, and `3` incomplete visual evidence. A pending player check stays open.

Keep source files and media stable until verification finishes. CheckThat records each plan's inputs before replay and checks them after the final control (including sibling dependencies, nested XML includes, load-on-demand siblings, shared Lua, harness, and requested fonts/textures). A changed input invalidates the handoff; `visual.inputs` records the fingerprint without media paths. A passing checkpoint also requires a completed Lua test on the same client build.

The browser observes a synthetic client scene. Keep native-only card judgments explicit in the review and hand them to the player. Read the [rendered card format](authoring-plans.md#declare-rendered-checks) and [test binding example](visual-setup.md#verify-rendered-plan-cards) before adding card checks.

## Verify both clients

`ct verify-addon` verifies an addon across Classic Era and WoW Forever at default offline level 11 (requiring Blizzard's UI code from `ct setup --ui-source` unless tests declare `level = 9`), ignoring `CT_TEST_LEVEL` and ambient `CT_UI_SOURCE_*` unless you pass `--ui-source`. Run only on trusted addon folders and hooks.

```sh
ct verify-addon examples/RowCheck examples/RowCheck/plans/row.yaml --expect-version 0.1.0 --offline-only --out build/row-offline.json
ct verify-addon examples/RowCheck examples/RowCheck/plans/row.yaml --expect-version 0.1.0 --dest evidence --probe <era-CTProbe.lua> --probe <forever-CTProbe.lua> --out build/row-verification.json
```

Key options and requirements:

- **Both TOCs & scenarios:** Both Era and Forever TOCs must name the same addon and version. Supply required scenarios in `tests/scenarios.json` (or `--scenarios FILE`), link applicable plan steps with `predicts`, and give each card at least one required assertion (diagnostic-only cards cannot confirm a pass). If the plan has an `offline:` block, `offline.tocs.era` and `offline.tocs.forever` must match the TOCs `ct test` selects.
- **Strict offline rules:** Fails on missing assertions, unlinked/unknown steps, confidence below `HIGH`, handled errors (even with `failOnError = false`), blocked combat/protected actions, retained frozen-table changes, disallowed secret keys, matched mocks in required scenarios or offline blocks, and nearest/redacted/stale measured calls. Runs up to 8 workers by default (`--jobs N` overrides).
- **Hooks & Blizzard UI source:** Pass `--hooks FILE` when your plan uses replay hooks. Pass `--ui-source` to validate explicit `CT_UI_SOURCE_ERA` / `CT_UI_SOURCE_FOREVER` pins on both clients.
- **Live evidence & probes:** For full verification (without `--offline-only`), collect finished runs into `--dest evidence` and supply each client's `CTProbe.lua` with repeatable `--probe FILE` after `/ctp behavior` and `/reload`. A complete run (every selected, applicable card has `pass`, `partial`, `fail`, or `skip`) counts as finished without `/ct end`. Conflicting revisions, unreadable files, build mismatches, or unresolved steps block verification.
- **Writer & error-coverage gates (live mode only):** Add `--require-attempt-writer VERSION` to require every matched attempt in one complete run per client to be opened and finished by that CheckThat version. Add `--require-error-coverage` to fail if any matched attempt has `formatRev < 10` or unconfirmed/blocked `errorCoverage`.
- **Exit codes:** `0` requested checks passed (`offlinePassed` for `--offline-only`, `verified` on both clients for full mode); `1` at least one check failed; `2` invalid input or setup error.

For JSON report format history (`ct verify-addon` formats 2–20), seeded harness fault details, and CTProbe calibration group codes (`H3`, `H5`, `W6`, `W19`, `W23`, `I4`), see [Maintain CheckThat](maintaining.md#verification-internals-report-formats-and-calibration).

### Prepare the remaining player checks

Add `--handoff build/review` to either `ct verify-addon` command. After offline checks pass, CheckThat writes `build/review/plan.ct` and `build/review/guide.txt` grouping unresolved steps by client, with prerequisites, exact `/ct focus` commands (replayed before writing; falls back to manual category instructions if over 255 characters), and continuation instructions for open runs or conflicts. Use a fresh output folder for each handoff.

If typed or chosen defaults are the only offline blockers on required scenarios that passed and predicted cards, use `--diagnostic-handoff build/diagnostic` instead. It writes a focused investigation guide naming those assumptions and exits `1` (keeping `offlinePassed` and `verified` false—never use a diagnostic guide as release evidence).

If `evidence` or `probeConflicts` flags a conflict, open attempt, or `selection-conflict`, inspect `ct status` and `ct show` before requesting more play: continue `pendingSteps` on the original character (check **Past runs** on `/ct settings home` and `/ct tracker`), resolve conflicts first, then `/reload` and re-collect.

## Hand off a visual check

```sh
ct verify-addon RowCheck RowCheck/plans/row.yaml --expect-version 0.1.0 --offline-only --handoff build/rows --out build/rows.json
```

Read `build/rows/guide.txt` before sending `build/rows/plan.ct`. This offline example prepares both clients. For current widget and timer comparisons, install [the author recorder](offline-and-recordings.md#3-install-ctprobe) and use `/ctp behavior` on each client. Wait for the timer confirmation before reloading. For an existing run, supply the [private live evidence](#verify-both-clients) so the guide can narrow the request or flag conflicting results.

Install RowCheck beside CheckThat. Import the plan and use the exact focus command for the client in the guide. Click **Select row 12** once. After the card advances, press **Run** to reload. CheckThat checks the restored selection automatically. A background card may finish before you reach it. The player judges whether the entire selected label is readable. Record **Partial** or **Fail** if the screen falls short, even when the saved index is correct.

When every selected card has a result, reload to save. No `/ct end` is required. A completed run can contain skipped or failed checks.

```sh
ct collect --plan RowCheck/plans/row.yaml --dest evidence
ct status --dest evidence
ct report --plan RowCheck/plans/row.yaml --dest evidence --expect-version 0.1.0 --strict
ct drift RowCheck/plans/row.yaml --addons . --tests RowCheck --dest evidence --expect-version 0.1.0 --require-evidence
```

Review each client separately. [Strict drift](harvesting.md#drift-ledger) requires matching evidence for predicted steps. A second successful run cannot erase a conflicting finished result. Keep the original records and investigate the discrepancy.

## Replay a discrepancy

If the offset assertion failed, take the run ID from `ct status`. Follow [Reproduce a failed numeric fact](authoring-plans.md#reproduce-a-failed-numeric-fact) to save the reduced case and replay it offline. RowCheck accepts 191 through 192. With a saved value of 190, exit code 1 means you reproduced the failure. Exit code 2 means the case could not be established.

If the offset was in range but the label was clipped, keep the visual failure. A passing number cannot resolve it. Keep raw saves, screenshots and reports private.
