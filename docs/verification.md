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
| Ask a player for missing evidence | [Hand off a visual check](#hand-off-a-visual-check) |
| Turn a failed value into a repeatable test | [Replay a discrepancy](#replay-a-discrepancy) |
| Integrate with an existing project | [Repository and CI layout](adopting.md) · [Coding agent procedure](agent-integration.md#procedure) |

## Start from a known toolkit

Run `ct doctor --tools`. Use **1.5.0** or a compatible newer toolkit for these examples. An older download may lack these commands. When reviewing an unreleased change, use the tools and examples from the same [development checkout](setup.md). The in-game addon alone does not install the CLI.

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

**Read confidence separately.** `HIGH` means the runner found no listed simulation problem. Even an empty callback can earn it. A required scenario checks what ran. A deliberate defect tests whether the assertion can catch the wrong outcome.

## Break the counter in a copy

```sh
ct verify-addon HelloCT HelloCT/plans/hello.yaml --expect-version 0.1.0 --offline-only --faults HelloCT/tests/faults.json --out build/offline.json --handoff build/review
```

This maintainer command runs more slowly than `ct test`. The original must pass. Then the verifier changes temporary copies and checks that each failure reaches the named assertion with the expected diagnostic.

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

Use this path for tests that depend on Blizzard helpers, templates or callbacks. First [prepare the two pinned checkouts](offline-and-recordings.md#run-blizzards-own-ui-lua-optional) with Git. Keep the printed paths in your environment. Return to the folder containing the example addons.

```sh
ct test HelloCT --require-scenarios HelloCT/tests/scenarios.json --ui-source --format json
```

Check `uiSourcePin` and `uiSourceProviders` on **each** client. A count shows that code loaded. If a particular function matters, require it with `--ui-helper NAME` and test its effect. The verifier needs its own `--ui-source` flag. Pinned Lua cannot establish final pixels, hardware input or server decisions.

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
