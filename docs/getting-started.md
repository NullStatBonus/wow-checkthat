# Test your addon with CheckThat

CheckThat tests your World of Warcraft Classic Era and Forever addon in two ways, with offline plan checks between them:

- **Fast Lua tests (`ct test`):** load your addon's TOC in a fake WoW client and test your Lua logic, events, saved variables, and mocks in seconds—without opening WoW.
- **Offline plan checks (`ct validate`, `ct offline`, `ct replay-flow`):** check that your test plan is valid, its steps flow cleanly on both clients, and its scripted checks pass before anyone launches the game.
- **Guided in-game plans (`/ct`):** step through real UI, combat, and gameplay tests in WoW while CheckThat checks your addon's debug logs and reported facts automatically.
- **Evidence reports (`ct collect`, `ct report`):** read WoW's saved variables back into Markdown, JSON, or JUnit reports for review and CI.

This guide takes you from setup to your first passing tests and report in under 10 minutes using the `HelloCT` starter addon.

## Before you start

Install the CheckThat tools, Python, and LuaJIT by following [Set up the tools](setup.md). Confirm your setup works:

```sh
ct doctor --tools
```

You should see `PyYAML and jsonschema found` and a path for `luajit`, with exit code `0`.

Next, copy `examples/HelloCT` from your CheckThat toolkit (inside `ct-test-plan/ct/examples/HelloCT`, `skills/plan/ct/examples/HelloCT`, or a git checkout) into a clean working folder.

Run every command below from the folder that **holds** `HelloCT`, not from inside `HelloCT/`.

`HelloCT` is a 30-line starter addon that counts `BAG_UPDATE` events, stores the count in `HelloCTDB`, and reports facts on `/hello`. It includes:

- `HelloCT/Core.lua` — the addon
- `HelloCT/HelloCT_Vanilla.toc` and `HelloCT/HelloCT_Camelot.toc` — TOC files for Classic Era and WoW Forever
- `HelloCT/tests/test_bags.lua` — two `ct test` unit tests
- `HelloCT/plans/hello.yaml` — a two-step in-game plan with an offline block

## 1. Run fast Lua tests without WoW

Run `HelloCT`'s unit tests on both Classic Era and WoW Forever:

```sh
ct test HelloCT
```

You see four passing tests (two on Era, two on Forever):

```text
ok    era      tests/test_bags.lua  a bag update is counted
ok    era      tests/test_bags.lua  /hello reports the count to CheckThat during a run
ok    forever  tests/test_bags.lua  a bag update is counted
ok    forever  tests/test_bags.lua  /hello reports the count to CheckThat during a run
era: Globals read as nil in this run (interface 11509):
  HelloCTDB
forever: Globals read as nil in this run (interface 16001):
  HelloCTDB
test: 4 passed, 0 failed
```

Seeing `HelloCTDB` under `Globals read as nil in this run` is normal. Saved variables start as `nil` on a first load. CheckThat prints this list so typos in global names stand out (see [Troubleshooting](troubleshooting.md#globals-read-as-nil-in-this-run-lists-your-saved-variable)).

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
5. Type `/reload` (or log out) so WoW saves the run to disk.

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
- **Write an in-game test plan:** [Write a plan](authoring-plans.md)
- **Script offline plan checks & CTProbe recordings:** [Offline plan checks and recordings](offline-and-recordings.md)
- **Log events, facts, entries, and commands cleanly:** [Make your addon testable](debug-logging.md)
- **Pick the right command for each check:** [Which command proves what](tools-guide.md)
- **Test both Classic Era and Forever and compare runs:** [Collect evidence](harvesting.md)
- **Add CheckThat to your addon repo and CI:** [Add CheckThat to an existing addon](adopting.md)
- **Draft plans and review runs with a coding agent:** [Plan skills](skills.md)
- **Hit an error or warning?** [Troubleshooting](troubleshooting.md)
