# CheckThat — Run your first addon test

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **Quick Start** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Test a bag counter on Classic Era and Forever. You can complete the first two sections without installing WoW. Continue in game only when you want to check a real bag move.

Already have an addon? [Add tests to your repository](adopting.md) or [give a coding agent the integration procedure](agent-integration.md#procedure).

## Before you start

Install the CheckThat tools, Python, and LuaJIT by following [Set up the tools](setup.md). Confirm your setup works:

```sh
ct doctor --tools
```

Check the toolkit version on the first line. This guide needs 1.9.0 or newer for default level 11, `ct init`, and `ct check`. You should see `PyYAML and jsonschema found` and a path for `luajit`, with exit code `0`.

`ct test` runs offline level 11 by default, which needs Blizzard's UI code once per game version. Run `ct setup --ui-source` once (needs LuaJIT, Git, and network access; [Run Blizzard's own UI Lua](offline-and-recordings.md#run-blizzards-own-ui-lua-optional)), or set `CT_TEST_LEVEL=9` to run `ct test` without it.

Next, copy `examples/HelloCT` from your CheckThat toolkit (inside `ct-test-plan/ct/examples/HelloCT`, `skills/plan/ct/examples/HelloCT`, or a git checkout) into a clean working folder.

Run the remaining commands **from the parent of `HelloCT/`**. If you see `Core.lua` in the current folder, move up one directory.

`HelloCT` is a 30-line starter addon that counts `BAG_UPDATE` events, stores the count in `HelloCTDB`, and reports facts on `/hello`. Open the [starter files](../examples/HelloCT/README.md) as you work.

- `HelloCT/Core.lua` — the addon
- `HelloCT/HelloCT_Vanilla.toc` and `HelloCT/HelloCT_Camelot.toc` — TOC files for Classic Era and WoW Forever
- `HelloCT/tests/test_bags.lua` — two `ct test` unit tests
- `HelloCT/tests/scenarios.json` — the expected assertions and events for each client
- `HelloCT/tests/faults.json` — two deliberate defects for the [next exercise](verification.md#break-the-counter-in-a-copy)
- `HelloCT/plans/hello.yaml` — a two-step in-game plan with an offline block
- `HelloCT/plans/hello.review.json` — the step-to-scenario review map read by `ct check` and `ct check-plan`

## 1. Run fast Lua tests without WoW

Run `HelloCT`'s unit tests on both Classic Era and WoW Forever:

```sh
ct test HelloCT
```

Look for `test: 4 passed, 0 failed`. The two tests run once per client. A first login starts with no `HelloCTDB`, so a nil read of that name is expected. [Investigate unexpected names](troubleshooting.md#globals-read-as-nil-in-this-run-lists-your-saved-variable).

Now check that all required behaviors actually ran.

```sh
ct test HelloCT --require-scenarios HelloCT/tests/scenarios.json
```

Look for `Scenarios: 4 of 4 verified`. The first test sends two bag events. If the second check disappears, the required scenario fails even if the callback finishes. [See how to catch a broken counter](verification.md#break-the-counter-in-a-copy).

Add `--confidence` to see simulation assumptions and claim coverage ([Read confidence separately](verification.md#name-the-expected-outcomes)), or `--timing` when a test file is slow ([Run `ct test`](addon-tests.md#run-ct-test)).

## Use your own addon

Run `ct init MyAddon` if your addon has no tests. It writes `tests/test_smoke.lua` and runs it. It never overwrites a file.

When you have a plan, run one command before you give it to a player:

```sh
ct check MyAddon MyAddon/plans/myaddon.yaml
```

It runs the handoff steps in order and stops at the first failure. It prints one line for each step and tells you the next command. It writes the `.ct` file and the reports to `build/`. The plan needs a `.review.json` file beside it. [See how to check a plan](verification.md#check-a-plan-before-handoff). A version 2 plan also needs `--visual` (add `--visual-profile synthetic` without local game fonts, or run `ct check-plan --visual --art DIR` when passing local artwork).

## 2. Validate the plan and run its offline checks

Validate the YAML plan against `HelloCT`'s TOC version, then run its `offline:` block on both clients:

```sh
ct validate HelloCT/plans/hello.yaml --addon-src HelloCT
ct offline HelloCT/plans/hello.yaml --addons . --client both
```

What a pass looks like:

- `ct validate` prints `ok` with no warnings.
- `ct offline` prints `offline: 6 passed, 0 failed` (three checks on Era and three on Forever), followed by the nil-read report and JUnit XML with `failures="0"`.

Notice `--addons .`: `hello.yaml` names `HelloCT/HelloCT_Vanilla.toc` and `HelloCT/HelloCT_Camelot.toc` relative to the folder you pass to `--addons`, which is why you run these commands from the parent folder of `HelloCT`.

**You can stop here for offline testing.** To test a real UI dependency or understand a conditional result, [read the verification guide](verification.md#check-what-supplied-the-answer).

If your own addon has a window or button, you can also test its rendered layout without WoW. Follow [Set up visual testing](visual-setup.md) and run the sample `ct check-plan --visual` check from the toolkit root. Both clients should pass the rendered card. The browser draws the simulated UI. Native appearance and protected actions still need in-game checks.

## 3. Dry-run the plan, compile it, and run it in WoW

Dry-run the plan's step flow in the fake client, then compile it into the `!CT1!` string WoW imports:

```sh
ct replay-flow HelloCT/plans/hello.yaml
ct compile HelloCT/plans/hello.yaml -o build/hello.ct
```

What a pass looks like:

- `ct replay-flow` plays the plan on both clients and ends each client with `replay ok`. (It also prints an `evidence assumed` warning because it dry-runs the plan without your addon to prove the step flow.)
- `ct compile` writes the compiled plan string to `build/hello.ct`.

Now run the plan in WoW:

1. Copy both `CheckThat` and `HelloCT` into your client's `Interface/AddOns/` folder and log in on any character, out of combat.
2. Type `/ct import`, paste the contents of `build/hello.ct`, and select **Start run**.
3. On step 1 (**Check the HelloCT version**), click **Run** (or type `/hello reset`). The count goes back to 0, chat shows `HelloCT: 0 bag updates`, and the card records a pass automatically.
4. On step 2 (**Move an item in your bags, then count**), open your bags, move any item to another slot, and click **Run**. Chat shows `HelloCT:` with a count of `1` or more, and the card records a pass automatically.
5. Once both cards have results, type `/reload` or log out to save them. You can leave the run open.

## 4. Collect the run and build a report

Back in your terminal (still in the folder that holds `HelloCT`), collect WoW's saved variables into an `evidence` folder, check that the files are readable, and generate a report:

```sh
ct collect --plan HelloCT/plans/hello.yaml --dest evidence
ct status --dest evidence
ct report --dest evidence
```

What a pass looks like:

- `ct collect` prints the saved-variables files it copied and ends with `collected: ... -> evidence`.
- `ct status` shows one row for your run with `2/2` done, `0` fail, `0` unverified, and `no problems: every revision is readable and none conflicts`.
- `ct report` prints the Markdown summary and writes the same summary to `evidence/REPORT.md`, with both steps marked `pass`.

Always pass `--dest evidence` when using an installed toolkit so updates never overwrite your collected runs. Keep `evidence/` and `build/` out of Git.

If `ct collect` does not find your WoW folder automatically, see [Point CheckThat at your WoW folder](setup.md#point-checkthat-at-your-wow-folder).

## Where to go next

- **Write Lua tests for your own addon:** [Test your addon's Lua](addon-tests.md) and [Testing cookbook](recipes.md)
- **Test visible controls or drive a browser click:** [Set up visual testing](visual-setup.md) and [RowCheck walkthrough](../examples/RowCheck/README.md#verify-rendered-selection)
- **Write an in-game test plan:** [Write a plan](authoring-plans.md)
- **Script offline plan checks & CTProbe recordings:** [Offline plan checks and recordings](offline-and-recordings.md)
- **Log events, facts, entries, and commands cleanly:** [Make your addon testable](debug-logging.md)
- **Pick the right command for each check:** [Which command proves what](tools-guide.md)
- **Test both Classic Era and Forever and compare runs:** [Collect evidence](harvesting.md)
- **Add CheckThat to your addon repo and CI:** [Add CheckThat to an existing addon](adopting.md)
- **Draft tests, plans, and reviews with a coding agent:** [Coding-agent skills](skills.md)
- **Hit an error or warning?** [Troubleshooting](troubleshooting.md)
