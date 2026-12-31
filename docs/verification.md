# CheckThat — Verify an addon on both clients

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

**Start with a behavior that would make you hold a release.** For a bag counter, two updates must leave the count at two. For a scrolling list, the row you picked must still be visible after a reload. The first question can be answered offline. The second needs a player to check the actual label.

| What you need | Where to start |
| --- | --- |
| Run a first test without WoW | [Quick Start](getting-started.md) |
| Prove the tests exercise a required behavior | [Name the expected outcomes](#name-the-expected-outcomes) |
| Test a known failure without editing the addon | [Break the counter in a copy](#break-the-counter-in-a-copy) |
| Use the game's UI code or find a simulation assumption | [Check what supplied the answer](#check-what-supplied-the-answer) |
| Check a plan against the addon and cut extra trips | [Check a plan before handoff](#check-a-plan-before-handoff) |
| Test what the addon draws or where a click lands | [First browser check](visual-setup.md) · [Verify the rendered handoff](#verify-the-rendered-handoff) |
| Ask a player for missing evidence | [Hand off a visual check](#hand-off-a-visual-check) |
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

**Read confidence separately.** `HIGH` means the runner found no listed simulation problem. Even an empty callback can earn it. The lines under **What this result covers** say which [types of claim](coverage.md#what-each-kind-of-test-can-prove) the tests touched. A required scenario checks what ran. A deliberate defect tests whether the assertion can catch the wrong outcome.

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

## Check what supplied the answer

| Report signal | What to do |
| --- | --- |
| `missingChecks` or `failedCheck` | Compare the labels and actual state changes against the scenario file. |
| `PARTIAL` | Read that scenario's `fidelity`. Identify the inferred call, default, event payload or missing template before relying on it. |
| An author fault survives | Make the intended wrong value observable. Verify the clean case and the failing copy again. |
| `workflow.conditional` or `workflow.blocked` | Resolve the listed dependency or collect the specific missing observation. See [diagnostic handoffs](addon-tests.md#prepare-the-remaining-player-checks). |

A supplied fixture can test how an addon reacts to a result. It cannot establish that a live client produces that result. The [support rubric](support-rubric.md) explains when a comparison counts. The [fixture index](addon-tests.md#the-ctx-reference) helps you choose inputs.

### Use Blizzard UI code

Default level 11 runs already load Blizzard's UI code from `ct setup --ui-source`. Use `--ui-source` and `--ui-helper` when you want to verify the pinned checkouts explicitly on level 9 tests or `ct verify-addon`. First [prepare the two pinned checkouts](offline-and-recordings.md#run-blizzards-own-ui-lua-optional) with Git. Keep the printed paths in your environment. Return to the folder containing the example addons.

```sh
ct test HelloCT --require-scenarios HelloCT/tests/scenarios.json --ui-source --format json
```

Check `uiSourcePin` and `uiSourceProviders` on **each** client. A count shows that code loaded. If a particular function matters, require it with `--ui-helper NAME` and test its effect. The verifier needs its own `--ui-source` flag. Pinned Lua cannot establish final pixels, hardware input or server decisions.

## Check a plan before handoff

Start with a small foundation plan that exercises the systems every feature needs. Run the same code paths players use. For example, let the real command show an alert, assert the frame is shown and read its text through the addon's entry. Leave the player one question. Does the text fit on screen?

Copy the toolkit’s `evals/ct-test-plan/fixtures/SampleAddon` folder beside `HelloCT` in the same writable folder. Try the [foundation example](../evals/ct-test-plan/fixtures/SampleAddon/plans/foundation.yaml) or the [bag counter](../examples/HelloCT/plans/hello.yaml).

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

When an addon checks for a missing provider, [test its fallback](addon-tests.md#test-an-expected-absence) in a required scenario. The same plan's offline block can reuse that evidence for the matching client, build and TOC. Each negative control runs the probe again. Standalone offline runs get no such credit. Use `uncachedItems` to test a cold item cache without supplying mock answers.

With absence evidence, `check-plan` report format 2 includes raw `nilReads` and the accepted or unverified names for each affected client. `verify-addon` format 19 and later include the evidence in the confidence and scenario results. The handoff still requires the plan's own assertions and controls.

Give CI the same command. Supply all plans for one addon in import order to check the whole journey. Use `--expect-version VERSION` for a fixed target, `--ui-source` for verified local UI code or `--hooks FILE` for one plan's trusted replay hooks. The check creates missing imports in `build/`. Recompile stale ones explicitly with `ct compile plans/NAME.yaml -o build/NAME.ct`. Rerun after edits to plans, reviews, tests, hooks, addon or toolkit. An import digest covers the compiled plan only.

For a format 1 plan, exit code `0` and `ready: true` mean the reviewed import passed offline (any failure without `--visual` exits `1`). Format 2 also requires the rendered handoff below. The report separates exact flow replay, real addon tests with their confidence and controls, and outstanding live observations on each client. Inspect any `partialSources` against the source. Rehearsal supplies expected facts and player verdicts. It cannot prove native event delivery or visual correctness. Keep diagnostic results marked unverified.

Use `--category ID` for a subset or `--retry ID` for a retry. Repeat either flag to add steps or categories. For example, add `--retry display --done alert` if the same run already proved the alert is open and it is still visible. Only the label needs another look. A new run needs fresh prerequisites. These options change the suggested route only. All offline checks still run.

### Verify the rendered handoff

For a format 2 plan, include the browser review in the exact-import gate. Keep the existing version 1 review file with scenario, assertion and live observation mappings.

```sh
ct check-plan ADDON plans/rendered.yaml --visual --art /path/to/private/art --out build/visual.json
```

Use your [extracted artwork or matching installation](addon-tests.md#private-artwork). Replace `--art DIR` with `--wow DIR` to read the installation. Reserve `--visual-profile synthetic` for controlled examples such as the [first rendered plan](visual-setup.md). Inspect the report for each client. Check that each required card, target, browser observation and input callback passed at its reviewed checkpoint. A missing, incomplete or failed observation blocks the rendered handoff. The input must hit the bound frame freshly before invoking its one Lua callback. A terminal `ctx.click` cannot establish that hit. Version 1 plans keep their ordinary offline gate. A version 2 handoff requires `--visual`.

With `--out build/visual.json`, the tool also writes `build/visual.junit.xml`. Keep the JSON and any diagnostic crops private. Under `--visual`, exit `0` means the requested checks passed, `1` reports a regression, `2` an invalid request or infrastructure error, and `3` incomplete visual evidence. A pending player check stays open.

Keep source files and media stable until verification finishes. CheckThat records each plan’s inputs before replay and checks them after the final control. This includes the addon, its declared sibling dependencies, nested XML includes, shared Lua files and harness. The runner also records sibling addons when it loads them on demand. It also checks the fonts and textures the renderer requested, including missing files that appear during the run. A changed input invalidates the handoff. Run the same command after edits finish. The report’s `visual.inputs` digest identifies the verified sources and media without including the media paths.

A passing checkpoint requires a completed Lua test on the same client build. If the runner stops after the browser takes a screenshot, the card stays incomplete.

The browser observes a synthetic client scene. Keep native-only card judgments explicit in the review and hand them to the player. The browser report does not settle a player's in-game verdict. For native clipping, compare against the exact client build, display scale, assets and on-screen result. Read the [rendered card format](authoring-plans.md#declare-rendered-checks) and [test binding example](addon-tests.md#verify-rendered-plan-cards) before adding card checks.

## Hand off a visual check

```sh
ct verify-addon RowCheck RowCheck/plans/row.yaml --expect-version 0.1.0 --offline-only --handoff build/rows --out build/rows.json
```

Read `build/rows/guide.txt` before sending `build/rows/plan.ct`. This offline example prepares both clients. For current widget and timer comparisons, install [the author recorder](offline-and-recordings.md#3-install-ctprobe) and use `/ctp behavior` on each client. Wait for the timer confirmation before reloading. For an existing run, supply the [private live evidence](addon-tests.md#verify-both-clients) so the guide can narrow the request or flag conflicting results.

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
